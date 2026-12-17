// Atlas Commander | foreground Windows session. Requires .NET Framework 4.8.
// Run(true) only validates public dependencies. No OAuth or tunnel in diagnostics.
// All subprocesses belong to a job owned by this console process.
using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

public sealed class AtlasSession {
    const string Repo = "https://github.com/MatheusAssali/atlas-commander-core.git";
    const string Revision = "c522524cb0fafceae7db30025752d5951ae0dafe";
    const string NodeVersion = "24.24.0";
    const string GitVersion = "2.56.1.2";
    const string GitRelease = "v2.56.1.windows.2";
    readonly string root, home, temp, repo, nodeDir, gitDir, node, git;
    readonly bool arm;
    readonly object gate = new object();
    readonly CancellationTokenSource cancellation = new CancellationTokenSource();
    readonly Handler handler;
    IntPtr job;
    bool ownsRoot, diagnostic;
    delegate bool Handler(uint signal);

    // JOB_OBJECT_EXTENDED_LIMIT_INFORMATION with KILL_ON_JOB_CLOSE.
    [StructLayout(LayoutKind.Sequential)]
    struct Limits {
        public long ProcessTime, JobTime;
        public uint Flags;
        public UIntPtr MinWorkingSet, MaxWorkingSet;
        public uint Active;
        public UIntPtr Affinity;
        public uint Priority, Scheduling;
        public ulong Reads, Writes, Other, BytesRead, BytesWritten, BytesOther;
        public UIntPtr ProcessMemory, JobMemory, PeakProcessMemory, PeakJobMemory;
    }
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern IntPtr CreateJobObject(IntPtr attributes, string name);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool SetInformationJobObject(IntPtr handle, int type, ref Limits limits, uint size);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool AssignProcessToJobObject(IntPtr handle, IntPtr process);
    [DllImport("kernel32.dll")]
    static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool SetConsoleCtrlHandler(Handler callback, bool add);

    AtlasSession() {
        string arch = Environment.GetEnvironmentVariable("PROCESSOR_ARCHITEW6432")
            ?? Environment.GetEnvironmentVariable("PROCESSOR_ARCHITECTURE");
        arm = arch == "ARM64";
        if (!arm && arch != "AMD64") throw new Exception("Use Windows x64 ou ARM64.");
        string parent = Path.GetFullPath(Path.GetTempPath());
        if (parent.StartsWith(@"\\") || (File.GetAttributes(parent) & FileAttributes.ReparsePoint) != 0)
            throw new Exception("O Atlas requer uma pasta temporaria local.");
        if (new DriveInfo(Path.GetPathRoot(parent)).AvailableFreeSpace < 1536L * 1024 * 1024)
            throw new Exception("Reserve 1,5 GiB livres no disco dos temporarios.");
        root = Path.Combine(parent, "Atlas-" + Guid.NewGuid().ToString("N").Substring(0,16));
        home = Path.Combine(root,"h");
        temp = Path.Combine(root,"t");
        repo = Path.Combine(root,"repo");
        nodeDir = Path.Combine(root, "node-v" + NodeVersion + "-win-" + (arm ? "arm64" : "x64"));
        gitDir = Path.Combine(root,"git");
        node = Path.Combine(nodeDir,"node.exe");
        git = Path.Combine(gitDir,@"cmd\git.exe");
        handler = HandleExit;
    }

    void Open() {
        job = CreateJobObject(IntPtr.Zero, null);
        Limits lim = new Limits { Flags = 0x2000 };
        if (job == IntPtr.Zero || !SetInformationJobObject(job,9,ref lim,(uint)Marshal.SizeOf(lim)))
            throw new Exception("Nao foi possivel vincular os processos a esta sessao.");
        if (Directory.Exists(root) || File.Exists(root)) throw new Exception("Pasta temporaria ja existe.");
        Directory.CreateDirectory(root);
        ownsRoot = true;
        foreach (string dir in new[]{ home, temp, repo, Path.Combine(home,"local"), Path.Combine(home,"roam") })
            Directory.CreateDirectory(dir);
        File.WriteAllText(Path.Combine(home,"gitconfig"),"");
        if (!SetConsoleCtrlHandler(handler,true)) throw new Exception("Console indisponivel.");
        Console.WriteLine("Pasta temporaria desta sessao: " + root);
    }

    void Stop() {
        lock (gate) {
            if (job != IntPtr.Zero) { CloseHandle(job); job = IntPtr.Zero; }
        }
        try { cancellation.Cancel(); } catch (ObjectDisposedException) { }
    }
    bool HandleExit(uint signal) {
        Stop();
        // Windows grants only a short cleanup window on console close.
        if (signal == 2 || signal == 5 || signal == 6) {
            try { Cleanup(4); } catch (Exception) { return false; }
        }
        return true;
    }
    bool Cleanup(int retries) {
        lock (gate) {
            if (!ownsRoot) return true;
            for (int n=0; n<=retries; n++) {
                try {
                    RemoveTree(root);
                    ownsRoot = false;
                    return true;
                } catch (IOException) { }
                  catch (UnauthorizedAccessException) { }
                Thread.Sleep(150);
            }
            return false;
        }
    }
    // Never follow junctions into another profile or remove files by wildcard.
    static void RemoveTree(string path) {
        var folder = new DirectoryInfo(path);
        if (!folder.Exists) { if (File.Exists(path)) throw new IOException("Pasta alterada."); return; }
        if ((folder.Attributes & FileAttributes.ReparsePoint) == 0) {
            foreach (FileSystemInfo item in folder.EnumerateFileSystemInfos()) {
                if ((item.Attributes & FileAttributes.Directory) != 0) RemoveTree(item.FullName);
                else {
                    if ((item.Attributes & (FileAttributes.ReparsePoint | FileAttributes.ReadOnly)) == FileAttributes.ReadOnly)
                        item.Attributes &= ~FileAttributes.ReadOnly;
                    item.Delete();
                }
            }
        }
        folder.Delete();
    }

    static void Verify(string file, string expected) {
        using (var input = File.OpenRead(file))
        using (var sha = SHA256.Create()) {
            var hex = BitConverter.ToString(sha.ComputeHash(input)).Replace("-","");
            if (!string.Equals(hex,expected,StringComparison.OrdinalIgnoreCase))
                throw new Exception("SHA-256 incorreto em " + Path.GetFileName(file) + ". Execucao cancelada.");
        }
    }
    void Download(string url, string sha, string folder) {
        string file = Path.Combine(root,Path.GetFileName(url));
        Console.WriteLine("Baixando " + Path.GetFileName(file) + " (limite de 3 min)...");
        using (var http = new HttpClient(new HttpClientHandler { UseCookies=false, AllowAutoRedirect=false }))
        using (var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellation.Token)) {
            timeout.CancelAfter(180000);
            http.Timeout = TimeSpan.FromSeconds(185);
            http.DefaultRequestHeaders.UserAgent.ParseAdd("Atlas-Session/1.0");
            var uri = new Uri(url);
            for (int step=0; ;step++) {
                using (var response=http.GetAsync(uri,HttpCompletionOption.ResponseHeadersRead,timeout.Token).GetAwaiter().GetResult()) {
                    int code = (int)response.StatusCode;
                    if (code >= 300 && code < 400 && step < 3 && response.Headers.Location != null) {
                        uri = new Uri(uri,response.Headers.Location);
                        if (uri.Scheme != "https" || uri.Port != 443 || uri.UserInfo != "" ||
                            !(uri.Host=="nodejs.org" || uri.Host=="github.com" || uri.Host=="release-assets.githubusercontent.com" || uri.Host=="objects.githubusercontent.com"))
                            throw new Exception("Destino de download recusado.");
                        continue;
                    }
                    if (code != 200) throw new Exception("Download indisponivel. HTTP " + code);
                    using (Stream stream = response.Content.ReadAsStreamAsync().GetAwaiter().GetResult())
                    using (timeout.Token.Register(stream.Dispose))
                    using (FileStream output = File.Open(file,FileMode.CreateNew,FileAccess.Write,FileShare.None)) {
                        byte[] buffer = new byte[65536];
                        int count;
                        while ((count=stream.Read(buffer,0,buffer.Length))>0) {
                            timeout.Token.ThrowIfCancellationRequested();
                            if (output.Length + count > 80L * 1024 * 1024) throw new Exception("Arquivo acima do limite.");
                            output.Write(buffer,0,count);
                        }
                    }
                    break;
                }
            }
        }
        Verify(file,sha);
        cancellation.Token.ThrowIfCancellationRequested();
        ZipFile.ExtractToDirectory(file,folder);
        File.Delete(file);
    }

    ProcessStartInfo Info(string exe, string args, bool isGit, bool pipe) {
        var info = new ProcessStartInfo(exe,args) {
            WorkingDirectory=isGit ? repo : root, UseShellExecute=false, RedirectStandardOutput=pipe
        };
        var env=info.EnvironmentVariables;
        env.Clear();
        foreach (var key in new[]{"SystemRoot","WINDIR","ComSpec","PATHEXT","PROCESSOR_ARCHITECTURE",
            "PROCESSOR_ARCHITEW6432","ProgramFiles","ProgramFiles(x86)","ProgramData","USERNAME","USERDOMAIN",
            "COMPUTERNAME","NUMBER_OF_PROCESSORS","LANG","TERM"}) {
            string value = Environment.GetEnvironmentVariable(key);
            if (!string.IsNullOrEmpty(value)) env[key] = value;
        }
        string sys=Environment.GetFolderPath(Environment.SpecialFolder.System);
        env["PATH"] = (isGit ? Path.GetDirectoryName(git) : nodeDir) + ";" + sys + ";" +
            Environment.GetFolderPath(Environment.SpecialFolder.Windows) + ";" + Path.Combine(sys,@"WindowsPowerShell\v1.0");
        env["USERPROFILE"]=env["HOME"]=home;
        env["HOMEDRIVE"]=home.Substring(0,2);
        env["HOMEPATH"]=home.Substring(2);
        env["TMP"]=env["TEMP"]=env["TMPDIR"]=temp;
        env["APPDATA"]=Path.Combine(home,"roam");
        env["LOCALAPPDATA"]=Path.Combine(home,"local");
        if (isGit) {
            env["GIT_CONFIG_NOSYSTEM"]="1";
            env["GIT_CONFIG_GLOBAL"]=Path.Combine(home,"gitconfig");
            env["GCM_CREDENTIAL_STORE"]="none";
            env["GCM_GITHUB_AUTHMODES"]="device";
            env["GCM_GUI_PROMPT"]="0";
            env["GCM_INTERACTIVE"]="1";
            env["GIT_TERMINAL_PROMPT"]=diagnostic ? "0" : "1";
            if (diagnostic) env["GCM_INTERACTIVE"]="never";
        } else {
            env["npm_config_cache"]=Path.Combine(home,"npm");
            env["npm_config_update_notifier"]="false";
        }
        return info;
    }

    int Child(string exe, string args, bool isGit, int seconds, string output) {
        cancellation.Token.ThrowIfCancellationRequested();
        using (var p = new Process { StartInfo=Info(exe,args,isGit,output!=null) }) {
            lock (gate) {
                cancellation.Token.ThrowIfCancellationRequested();
                if (job == IntPtr.Zero) throw new OperationCanceledException();
                if (!p.Start()) throw new Exception("Falha ao iniciar o processo local.");
                if (!AssignProcessToJobObject(job,p.Handle) && !p.HasExited) {
                    p.Kill();
                    throw new Exception("O Windows nao permitiu isolar os processos da sessao.");
                }
            }
            using (var file = output==null ? null : File.Open(output,FileMode.CreateNew,FileAccess.Write,FileShare.None)) {
                var copy = file==null ? null : p.StandardOutput.BaseStream.CopyToAsync(file);
                if (!p.WaitForExit(seconds > 0 ? seconds * 1000 : Timeout.Infinite)) {
                    Stop();
                    throw new TimeoutException("Tempo limite de " + seconds + " s excedido.");
                }
                if (copy != null && !copy.Wait(15000)) throw new IOException("Tempo de leitura excedido.");
                cancellation.Token.ThrowIfCancellationRequested();
                return p.ExitCode;
            }
        }
    }

    void Git(string args, int seconds, string file=null) {
        const string local = "-c credential.helper= -c credential.helper=manager -c credential.credentialStore=none " +
            "-c credential.gitHubAuthModes=device -c http.sslBackend=schannel -c protocol.file.allow=never ";
        if (Child(git,local+args,true,seconds,file)!=0)
            throw new Exception("Nao foi possivel preparar o Git ou ler a versao privada. Confira o acesso e a rede.");
    }
    void ReadBlob(string name, string sha) {
        string file = Path.Combine(root,name);
        Git("cat-file blob " + Revision + ":" + name,60,file);
        Verify(file,sha);
    }
    int Start(bool check) {
        diagnostic=check;
        Open();
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
        Console.WriteLine("Atlas temporario | Windows " + (arm ? "ARM64" : "x64"));
        Download("https://github.com/git-for-windows/git/releases/download/" + GitRelease +
            "/MinGit-" + GitVersion + (arm ? "-arm64.zip" : "-64-bit.zip"),
            arm ? "84ae1d8b39131a6ad363004a3681cc9fa7490ce8eb82bc4f956fa047a2701caf"
                : "e9a9cad9be796c049d2bf709aadb728d85615011675b8e0c67548bda66f30d28",gitDir);
        Git("--version",30);
        Git("credential-manager --version",60);
        Git("init --bare --quiet --template= .",30);
        if (check) {
            // Verify the same HTTPS and binary read path on a public historical commit.
            // No helper, account credentials, private URL or interactive prompt.
            const string publicPin = "7e55905957fa1f64ef1f4d021444088915b99d3b";
            Git("-c credential.helper= fetch --quiet --no-tags --no-recurse-submodules --depth=1 https://github.com/MatheusAssali/atlas-commander.git " + publicPin,90);
            string probe = Path.Combine(root,"public.txt");
            Git("cat-file blob " + publicPin + ":login.cjs",30,probe);
            Verify(probe,"fe11d637985f3cfe011e2f7f77f608a373a1cd0708d3171e0cd1e3e0053c38b9");
            Console.WriteLine("ATLAS_READ_OK");
        } else {
            Console.WriteLine("Abra https://github.com/login/device no seu celular. Use apenas o codigo desta janela.");
            Console.WriteLine("Nao digite senha ou token do GitHub no computador. Ctrl+C cancela. Prazo de 15 minutos.");
            Git("fetch --quiet --no-tags --no-recurse-submodules --depth=1 " + Repo + " " + Revision,900);
            ReadBlob("package.json","c723151ef8c2997c15572d41f20ed44592157c3392113ebba505171147a87412");
            ReadBlob("bootstrap.cjs","a1a94669064713021ccb87fda4c3060790dea770f30aee0495fc4f233f3ed5c9");
            ReadBlob("runtime.json.gz","f83c0c426b1782bf0c4c4ecf46f12b3156ab2abcf232256e5b7b19449c4e3691");
            Console.WriteLine("Versao verificada. O acesso local do Git terminou.");
        }
        RemoveTree(repo);
        RemoveTree(gitDir);
        Download("https://nodejs.org/dist/v" + NodeVersion + "/" + Path.GetFileName(nodeDir) + ".zip",
            arm ? "e182bd1026a6811c5ef22d8380dcc0bbb78006f752ee911f830f9b418e0da22f"
                : "97cde0e6f2bfc44422cdb37ea507ca06f257b8bd70852ee532d44684e46561fc",root);
        if (!File.Exists(Path.Combine(nodeDir,@"node_modules\npm\bin\npm-cli.js"))) throw new Exception("npm indisponivel.");
        if (check) {
            if (Child(node,"--version",false,30,null)!=0) throw new Exception("Falha no Node.js");
            var js = "const e=process.env,os=require('os'),p=require('path');" +
                "if(e.GITHUB_TOKEN||e.GH_TOKEN||e.CONTROL_PLANE_API_KEY||e.GCM_CREDENTIAL_STORE||e.NODE_OPTIONS||" +
                "os.homedir()!==p.join(process.cwd(),'h')||os.tmpdir()!==p.join(process.cwd(),'t')||" +
                "e.npm_config_cache!==p.join(os.homedir(),'npm'))process.exit(40);" +
                "require('fs').writeFileSync(p.join(os.homedir(),'probe.txt'),'ok')";
            if (Child(node,"-e \"" + js + "\"",false,30,null)!=0) throw new Exception("Falha de isolamento.");
            if (!File.Exists(Path.Combine(home,"probe.txt"))) throw new Exception("Teste incompleto.");
            // Exercise the registered close handler with a live, inert child.
            // The test never sends a console event to the runner.
            using (var child = new Process { StartInfo=Info(node,"-e \"setTimeout(()=>{},60000)\"",false,false) }) {
                if (!child.Start()) throw new Exception("Teste indisponivel.");
                if (!AssignProcessToJobObject(job,child.Handle)) {
                    child.Kill();
                    throw new Exception("Falha no teste do grupo de processos.");
                }
                HandleExit(2);
                if (!child.WaitForExit(5000) || Directory.Exists(root)) throw new Exception("Falha ao encerrar a sessao.");
                Console.WriteLine("ATLAS_CLOSE_OK");
            }
            return 0;
        }
        Console.WriteLine("Mantenha a janela aberta. Para encerrar, pressione Ctrl+C e aguarde a limpeza.");
        return Child(node,"bootstrap.cjs remote",false,0,null);
    }

    public static int Run(bool check) {
        if (!check) {
            if (Console.IsInputRedirected || Console.IsOutputRedirected || Console.IsErrorRedirected) {
                Console.Error.WriteLine("Abra um terminal interativo. O Atlas nao iniciou.");
                return 2;
            }
            Console.WriteLine("Atlas temporario | " + Environment.MachineName);
            Console.WriteLine("O espaco autorizado podera ler e gravar arquivos e executar comandos como seu usuario.");
            Console.WriteLine("Use uma maquina confiavel que voce pode administrar. Alteracoes feitas nos seus arquivos permanecem.");
            Console.WriteLine("O Git Credential Manager pode pedir permissoes sobre repositorios, gists e workflows no GitHub.");
            Console.Write("Digite SIM para iniciar esta sessao ou pressione Enter para sair: ");
            if (!string.Equals(Console.ReadLine(),"SIM",StringComparison.OrdinalIgnoreCase)) return 2;
        }
        var previous = ServicePointManager.SecurityProtocol;
        AtlasSession s = null;
        int result = 1;
        try {
            s = new AtlasSession();
            result = s.Start(check);
        } catch (OperationCanceledException) {
            Console.Error.WriteLine("Sessao cancelada ou tempo limite excedido.");
            result = 130;
        } catch (Exception e) {
            Console.Error.WriteLine("Atlas - " + e.GetBaseException().Message);
        } finally {
            ServicePointManager.SecurityProtocol = previous;
            if (s!=null) {
                s.Stop();
                if (s.Cleanup(10)) Console.WriteLine("Sessao encerrada. Pasta temporaria removida.");
                else {
                    Console.Error.WriteLine("Limpeza incompleta. Confira somente " + s.root);
                    result = 3;
                }
                SetConsoleCtrlHandler(s.handler,false);
                s.cancellation.Dispose();
            }
        }
        if (check && result==0) Console.WriteLine("ATLAS_CHECK_OK");
        return result;
    }
}
