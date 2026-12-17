'use strict';

// Portable GitHub CLI. No npm dependencies, PATH changes or credentials.
const { createHash } = require('node:crypto');
const { createReadStream } = require('node:fs');
const { lstat, mkdir, mkdtemp, readFile, rename, rm, writeFile } = require('node:fs/promises');
const { homedir } = require('node:os');
const { isAbsolute, join } = require('node:path');
const { gunzipSync, inflateRawSync } = require('node:zlib');

// Source: https://api.github.com/repos/cli/cli/releases/tags/v2.108.0
// Upgrade the version and all six GitHub release asset SHA-256 digests together.
const version = '2.108.0';
const pins = {
  linux_amd64: '09e70fd99387e52be0194131aafbac111d3404970ccc0a936f77654bba5f691e',
  linux_arm64: '46bb1b078dc84ce817b6a14dc1eeb3e1d7c7e6c16f61a84b73ed8a2f4466df02',
  macOS_amd64: '6cbee34b495083414c5d24539741b1cd0628ac96f8ee1007ca205f1a4a3f50c4',
  macOS_arm64: '1d64e18a3b08c9c22109179b4c7e71efee59851afdcf36a67f0dbedbb77dc509',
  windows_amd64: 'fbf16c540c4c167fd0b55da15e52cd62ee47a36bdb54e3092583699eff301ef7',
  windows_arm64: 'b5c83ab9c836e89ebbe779902495565903b9eddf98688c7bf4af8898693c087e',
};
const os = { darwin: 'macOS', linux: 'linux', win32: 'windows' }[process.platform];
const target = os + '_' + (process.arch === 'x64' ? 'amd64' : process.arch);
const stem = 'gh_' + version + '_' + target;
const archive = stem + (os === 'linux' ? '.tar.gz' : '.zip');
const binary = os === 'windows' ? 'gh.exe' : 'gh';
const entry = (os === 'windows' ? '' : stem + '/') + 'bin/' + binary;
const downloadLimit = 20 * 1024 * 1024;
const maxOutputLength = 96 * 1024 * 1024;
const invalid = () => Error('Cache do GitHub CLI inválido. Confira os arquivos e permissões em ~/.atlas-commander/github-cli.');
const hash = data => createHash('sha256').update(data).digest('hex');

async function download() {
  const signal = AbortSignal.timeout(90_000);
  let url = new URL('https://github.com/cli/cli/releases/download/v' + version + '/' + archive);
  for (let i = 0; i < 4; i++) {
    const response = await fetch(url, { signal, redirect: 'manual', credentials: 'omit' });
    if (response.status === 200 && response.body && Number(response.headers.get('content-length')) <= downloadLimit) {
      const chunks = [];
      let total = 0;
      for await (const chunk of response.body) {
        total += chunk.byteLength;
        if (total > downloadLimit) throw invalid();
        chunks.push(chunk);
      }
      return Buffer.concat(chunks, total);
    }
    await response.body?.cancel();
    const location = response.headers.get('location');
    if (!location || ![301, 302, 303, 307, 308].includes(response.status)) break;
    url = new URL(location, url);
    if (url.protocol !== 'https:' || url.port || url.username || url.password ||
        !['release-assets.githubusercontent.com', 'objects.githubusercontent.com'].includes(url.hostname)) break;
  }
  throw invalid();
}

// These readers accept the pinned GoReleaser archives only. Read one fixed
// entry into memory. Never use an archive path as a filesystem destination.
function readTar(bytes) {
  const tar = gunzipSync(bytes, { maxOutputLength });
  for (let i = 0; i + 512 <= tar.length;) {
    const name = tar.toString('utf8', i, i + 100).split('\0')[0];
    const size = parseInt(tar.toString('ascii', i + 124, i + 136), 8);
    if (!name || !Number.isSafeInteger(size) || size < 0 || i + 512 + size > tar.length) break;
    if (name === entry && [0, 48].includes(tar[i + 156])) return tar.subarray(i + 512, i + 512 + size);
    i += 512 + Math.ceil(size / 512) * 512;
  }
  throw invalid();
}

function readZip(zip) {
  // Read sizes from the central directory, since Go uses data descriptors.
  const end = zip.length - 22;
  if (end < 0 || zip.readUInt32LE(end) !== 0x06054b50) throw invalid();
  for (let i = zip.readUInt32LE(end + 16); i + 46 <= end;) {
    if (zip.readUInt32LE(i) !== 0x02014b50) break;
    const nameEnd = i + 46 + zip.readUInt16LE(i + 28);
    if (zip.toString('utf8', i + 46, nameEnd) === entry) {
      const local = zip.readUInt32LE(i + 42);
      if (zip.readUInt32LE(local) !== 0x04034b50) break;
      const start = local + 30 + zip.readUInt16LE(local + 26) + zip.readUInt16LE(local + 28);
      const data = zip.subarray(start, start + zip.readUInt32LE(i + 20));
      const method = zip.readUInt16LE(i + 10);
      if (method !== 0 && method !== 8) break;
      const out = method === 0 ? data : inflateRawSync(data, { maxOutputLength });
      if (out.length !== zip.readUInt32LE(i + 24)) break;
      return out;
    }
    i = nameEnd + zip.readUInt16LE(i + 30) + zip.readUInt16LE(i + 32);
  }
  throw invalid();
}

async function check(path, directory = false) {
  const info = await lstat(path);
  if (directory ? !info.isDirectory() : !info.isFile() || info.nlink !== 1) throw invalid();
  if (os !== 'windows' && (info.uid !== process.getuid() || (info.mode & 0o022))) throw invalid();
  return info;
}

async function verify(dir, install = false) {
  await check(dir, true);
  const file = join(dir, archive);
  if ((await check(file)).size > downloadLimit) throw invalid();
  const bytes = await readFile(file);
  if (hash(bytes) !== pins[target]) throw Error('SHA-256 do pacote do GitHub CLI divergente. Execução cancelada.');
  const expected = os === 'linux' ? readTar(bytes) : readZip(bytes);
  if (!expected.length) throw invalid();
  const path = join(dir, binary);
  if (install) await writeFile(path, expected, { flag: 'wx', mode: 0o700 });
  const info = await check(path);
  if (info.size !== expected.length || (os !== 'windows' && !(info.mode & 0o100))) throw invalid();
  const actual = createHash('sha256');
  for await (const chunk of createReadStream(path)) actual.update(chunk);
  if (actual.digest('hex') !== hash(expected)) throw invalid();
  return path;
}

/** Return an absolute gh path after validating both the archive and executable on every use. */
async function getGitHubCLI() {
  if (!Object.hasOwn(pins, target)) throw Error('Plataforma sem GitHub CLI portátil. Instale o gh em https://cli.github.com/.');
  let base = homedir();
  if (!isAbsolute(base)) throw invalid();
  for (const part of ['.atlas-commander', 'github-cli', version]) {
    base = join(base, part);
    try { await mkdir(base, { mode: 0o700 }); }
    catch (error) { if (error.code !== 'EEXIST') throw error; }
    await check(base, true);
  }
  const dir = join(base, target);
  const existing = await lstat(dir).catch(error => {
    if (error.code !== 'ENOENT') throw error;
  });
  if (existing) return verify(dir);
  const stage = await mkdtemp(join(base, '.download-'));
  try {
    process.stderr.write('Baixando o GitHub CLI oficial ' + version + ' para ' + target + '…\n');
    const bytes = await download().catch(() => {
      throw Error('Falha ao baixar o GitHub CLI. Confira o acesso HTTPS ao GitHub. Limites de 90 segundos e 20 MiB.');
    });
    await writeFile(join(stage, archive), bytes, { flag: 'wx', mode: 0o600 });
    await verify(stage, true);
    try { await rename(stage, dir); }
    catch (error) {
      if (!['EEXIST', 'ENOTEMPTY', 'EPERM', 'EACCES'].includes(error.code)) throw error;
      return await verify(dir); // Another invocation may have installed it first.
    }
    return join(dir, binary);
  } finally {
    await rm(stage, { recursive: true, force: true, maxRetries: 3 });
  }
}

module.exports = { getGitHubCLI };
