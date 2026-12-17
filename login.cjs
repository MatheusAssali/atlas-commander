#!/usr/bin/env node
'use strict';

// Public entry point. GitHub handles authentication. The launcher accepts
// neither a token nor a custom repository, branch, URL or command line.
const { createHash } = require('node:crypto');
const { spawn, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const { tmpdir } = require('node:os');
const { delimiter, isAbsolute, join, resolve } = require('node:path');
const { getGitHubCLI } = require('./gh-cli.cjs');

const repo = 'MatheusAssali/atlas-commander-core';
const revision = 'b50889eabe44fa43e42809bfd8101cb0d58c3a51';
const pins = Object.freeze({
  'package.json':    'c723151ef8c2997c15572d41f20ed44592157c3392113ebba505171147a87412',
  'bootstrap.cjs':   '4659f7a1556ed87697df7a4fd6ab9e97e809414f03e0db1fd1681494939f1d41',
  'runtime.json.gz': 'f83c0c426b1782bf0c4c4ecf46f12b3156ab2abcf232256e5b7b19449c4e3691'
});
const site = 'https://github.com/login/device';
const actions = ['remote', 'status', 'devices', 'tools', 'mcp', 'setup', 'remove', 'start'];
const say = msg => console.error('Atlas • ' + msg);
const win = process.platform === 'win32';

// Exclude npm's project shims and relative search paths from auth subprocesses.
const search = (process.env.PATH || '').split(delimiter).map(p => p.replace(/^"(.*)"$/, '$1'))
  .filter(p => isAbsolute(p) && resolve(p) !== process.cwd() && !/(^|[\\/])node_modules([\\/]|$)/i.test(p));
function locate(name) {
  for (const dir of search) {
    const file = join(dir, name + (win ? '.exe' : ''));
    try {
      fs.accessSync(file, fs.constants.X_OK);
      if (fs.statSync(file).isFile()) return file;
    } catch { /* skip missing PATH entries */ }
  }
}
function authEnv() {
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) =>
    !/^(?:PATH$|NODE_OPTIONS$|NODE_PATH$|OPENAI_|CONTROL_PLANE_|ATLAS_|npm_|GIT_DIR$|GIT_WORK_TREE$|GH_DEBUG$|GH_HOST$|GH_REPO$)/i.test(key)));
  return { ...env, PATH:search.join(delimiter), GH_HOST:'github.com', GH_NO_UPDATE_NOTIFIER:'1',
    GH_NO_EXTENSION_UPDATE_NOTIFIER:'1', GH_PAGER:'', GIT_TERMINAL_PROMPT:'0', GCM_INTERACTIVE:'never',
    GIT_ASKPASS:'', GIT_SSH_COMMAND:'ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o UpdateHostKeys=no -o ConnectTimeout=5' };
}

function command(cwd, env, file, args, timeout, mode = 'ignore') {
  return spawnSync(file, args, {cwd, env, timeout, maxBuffer:2 * 1024 * 1024,
    windowsHide:mode !== 'inherit', stdio:mode === 'pipe' ? ['ignore','pipe','ignore'] : mode});
}

// Do not check out or execute anything downloaded until the entire release
// matches the three independent digests. Preserve bytes on Windows as well.
function readRelease(read) {
  return Object.keys(pins).map(name => {
    const result = read(name);
    if (result.error?.code === 'ETIMEDOUT') throw Error('Download excedeu 60 s. Verifique a rede.');
    if (result.status !== 0 || !result.stdout?.length) {
      throw Error('Sem acesso à versão privada. Confira a rede e a conta em gh auth status. Para trocar de conta use gh auth switch.');
    }
    if (createHash('sha256').update(result.stdout).digest('hex') !== pins[name]) {
      throw Error('Falha de integridade em ' + name + '. Execução cancelada.');
    }
    return [name, result.stdout];
  });
}
function fromGit(cwd, env) {
  const git = locate('git');
  if (!git) return;
  const run = (args, timeout, mode) => command(cwd, env, git,
    ['-c','protocol.file.allow=never','-c','credential.interactive=false',...args],timeout,mode);
  if (run(['init','--quiet','--bare','--template=','.'], 5000).status !== 0) return;
  for (const url of ['https://github.com/' + repo + '.git','git@github.com:' + repo + '.git']) {
    const fetch = run(['fetch','--no-tags','--depth=1','--no-recurse-submodules','--quiet',url,revision],120_000);
    if (fetch.status === 0) {
      return readRelease(name => run(['cat-file','blob',revision + ':' + name],60_000,'pipe'));
    }
  }
}

async function fromCLI(cwd, env) {
  let gh = locate('gh');
  if (!gh) {
    say('Se precisar entrar no GitHub, use ' + site + ' com o código do seu terminal.');
    gh = await getGitHubCLI();
  }
  const run = (args, timeout, mode) => command(cwd, env, gh, args, timeout, mode);
  // A short kill timeout during a refresh can invalidate a rotating credential.
  const status = run(['auth','status','--hostname','github.com','--active'],120_000);
  if (status.error) throw Error('O GitHub CLI não respondeu. Verifique a instalação e a conexão com o GitHub.');
  // Older installed gh clients may not implement --active.
  const active = status.status === 0 || (status.status === 1 && run(['auth','status','--hostname','github.com'],120_000).status === 0);
  if (!active) {
    say('Entre na conta que tem acesso ao Atlas em ' + site);
    say('Use apenas o código mostrado pelo GitHub CLI neste terminal. Não o compartilhe.');
    if (env.GH_TOKEN || env.GITHUB_TOKEN) throw Error('A credencial GitHub do ambiente não está válida. Confira gh auth status.');
    if (!process.stdin.isTTY || !process.stderr.isTTY) throw Error('Abra um terminal interativo para autorizar o acesso.');
    const login = run(['auth','login','--hostname','github.com','--git-protocol','https','--web'],900_000,'inherit');
    if (login.error?.code === 'ETIMEDOUT') throw Error('O prazo de 15 minutos para o login terminou. Execute o comando novamente.');
    if (login.status !== 0) throw Error('Login cancelado ou incompleto. O Atlas não foi iniciado.');
    say('Login concluído. Verificando a versão privada…');
  }
  return readRelease(name => run(['api','--hostname','github.com','-H','Accept: application/vnd.github.raw+json',
    'repos/' + repo + '/contents/' + name + '?ref=' + revision],60_000,'pipe'));
}

function launch(cwd, action, options) {
  // Never pass GitHub environment credentials to the runtime or its children.
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) =>
    !/^(?:GH_|GITHUB_|GIT_ASKPASS$|NODE_OPTIONS$|NODE_PATH$)/i.test(key)));
  const child = spawn(process.execPath,[join(cwd,'bootstrap.cjs'),action,...options], {stdio:'inherit',env});
  return new Promise((done, fail) => {
    const handlers = new Map();
    for (const signal of ['SIGINT','SIGTERM','SIGHUP']) {
      const forward = () => { if (child.exitCode === null && !child.killed) child.kill(signal); };
      handlers.set(signal, forward);
      process.on(signal, forward);
    }
    child.once('error', () => fail(Error('Falha ao iniciar o Atlas.')));
    child.once('close', (code, signal) => {
      for (const [name, handler] of handlers) process.off(name, handler);
      done(code ?? (signal === 'SIGINT' ? 130 : 1));
    });
  });
}

async function main([action, ...args]) {
  if (['--version','-v'].includes(action)) {
    console.log(require('./package.json').version);
    return 0;
  }
  if (!action || ['--help','-h','help'].includes(action) || args[0] === '--help') {
    console.log('Atlas Commander • npx -y MatheusAssali/atlas-commander remote');
    console.log(actions.join(' | '));
    console.log('Windows com kit pessoal ativado: atlas-commander.cmd remote. Ctrl+C desconecta.');
    console.log('Use status para testar o MCP local. No serviço privado configurado, remote aceita --logout ou --no-persist-session.');
    console.log('Se solicitado, autorize o GitHub em ' + site + ' e mantenha o terminal aberto.');
    return 0;
  }
  const deviceOption = action === 'remote' && args.length === 1 &&
    ['--logout','--no-persist-session'].includes(args[0]);
  if ((args.length && !deviceOption) || !actions.includes(action)) throw Error('Use npx -y MatheusAssali/atlas-commander remote');
  if (deviceOption && !(process.env.ATLAS_COMMANDER_SERVER_URL && process.env.ATLAS_COMMANDER_AUTH_URL)) {
    throw Error('Esta opção exige um serviço privado configurado. Para encerrar a conexão do túnel use Ctrl+C.');
  }
  const [major,minor] = process.versions.node.split('.').map(Number);
  if (major < 22 || (major === 22 && minor < 12)) throw Error('Use Node.js 22.12 ou posterior.');
  if (!['linux','darwin','win32'].includes(process.platform) || !['arm64','x64'].includes(process.arch)) {
    throw Error('Use Windows, macOS ou Linux em x64 ou ARM64.');
  }
  const temp = fs.mkdtempSync(join(tmpdir(),'atlas-login-'));
  try {
    say('Verificando acesso ao Atlas Commander…');
    const git = join(temp,'git');
    fs.mkdirSync(git,{mode:0o700});
    const env = authEnv();
    const release = fromGit(git,env) || await fromCLI(temp,env);
    fs.rmSync(git,{recursive:true,force:true,maxRetries:3});
    for (const [name, bytes] of release) fs.writeFileSync(join(temp,name),bytes,{mode:0o600,flag:'wx'});
    return await launch(temp,action,args);
  } finally {
    fs.rmSync(temp,{recursive:true,force:true,maxRetries:3});
  }
}

main(process.argv.slice(2)).then(code => { process.exitCode = code; }).catch(error => {
  say(error.message);
  process.exitCode = 1;
});
