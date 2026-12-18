using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Drawing;
using System.Diagnostics;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Runtime.CompilerServices;
using System.Web.Script.Serialization;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

[assembly: AssemblyTitle("Auralis")]
[assembly: AssemblyProduct("Auralis")]
[assembly: AssemblyVersion("5.0.0.0")]
[assembly: AssemblyFileVersion("5.0.0.0")]

internal static class Program
{
    internal static string Home, Output;
    internal static bool Test;
    internal static int Result;
    internal static readonly UTF8Encoding Utf8 = new UTF8Encoding(false);
    internal static byte[] Bytes(string resource)
    {
        using (var stream = typeof(Program).Assembly.GetManifestResourceStream(resource))
        using (var b = new MemoryStream()) { stream.CopyTo(b); return b.ToArray(); }
    }

    internal static void Save(string file, string value)
    {
        var temp = file + ".new";
        File.WriteAllText(temp, value, Utf8);
        if (File.Exists(file)) File.Replace(temp, file, null);
        else File.Move(temp, file);
    }

    internal static void Log(string value)
    {
        if (Test) File.AppendAllText(Path.Combine(Output, "test.log"), value + "\r\n", Utf8);
    }

    [STAThread]
    static int Main(string[] args)
    {
        Test = args.Contains("--self-test");
        Output = AppDomain.CurrentDomain.BaseDirectory;
        Home = Test ? Path.Combine(Path.GetTempPath(), "Auralis-" + Guid.NewGuid().ToString("N"))
            : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AuralisDesktopTest");
        Result = Test ? 1 : 0;
        AppDomain.CurrentDomain.AssemblyResolve += (sender, e) => {
            var n = new AssemblyName(e.Name).Name;
            if (n == "Microsoft.Web.WebView2.Core" || n == "Microsoft.Web.WebView2.WinForms")
                return Assembly.Load(Bytes(n + ".dll"));
            return null;
        };
        bool first;
        using (var guard = new Mutex(true, Test ? null : @"Local\Auralis-Desktop-Test-v1", out first))
        {
            if (!first) { MessageBox.Show("Auralis est déjà ouvert. Retrouve sa fenêtre dans la barre des tâches.", "Auralis"); return 0; }
            try
            {
                string runtime = Path.Combine(Home, "WebView2-1.0.3537.50");
                Directory.CreateDirectory(runtime);
                var loader = Path.Combine(runtime, "WebView2Loader.dll");
                var bytes = Bytes("WebView2Loader.dll");
                if (!File.Exists(loader) || !bytes.SequenceEqual(File.ReadAllBytes(loader)))
                    File.WriteAllBytes(loader, bytes);
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.ThreadException += (s,e) => Report(e.Exception);
                Run(runtime);
            }
            catch (Exception ex) { Report(ex); return 1; }
            return Result;
        }
    }

    [MethodImpl(MethodImplOptions.NoInlining)]
    static void Run(string runtime)
    {
        CoreWebView2Environment.SetLoaderDllFolderPath(runtime);
        Application.Run(new PlayerWindow());
    }

    internal static void Report(Exception ex)
    {
        if (Test) { Log(ex.ToString()); Result = 1; Application.Exit(); return; }
        MessageBox.Show("Auralis a rencontré un problème.\n" + ex.Message, "Auralis", MessageBoxButtons.OK, MessageBoxIcon.Warning);
    }
}

internal class MessageData
{
    public string cmd { get; set; }
    public string value { get; set; }
    public int ticket { get; set; }
    public string data { get; set; }
    public bool ai {get;set;}
    public bool online {get;set;}
    public bool force {get;set;}
    public double seconds {get;set;}
    public double left { get; set; }
    public double top { get; set; }
    public double right { get; set; }
    public double bottom { get; set; }
}

internal sealed partial class PlayerWindow : Form
{
    const string Site = "https://auralis.invalid/";
    const string LyraUrl = "https://listen.lyramusic.app/";
    const string Store = "https://apps.microsoft.com/detail/9nkg57pvd5bq?hl=fr-BE&gl=BE";
    readonly WebView2 ui = new WebView2();
    readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = 67108864 };
    readonly string statePath = Path.Combine(Program.Home,"library.json");
    readonly string folderPath = Path.Combine(Program.Home,"folder.txt");
    readonly byte[] html = Program.Bytes("Auralis.html");
    MusicIndex index = new MusicIndex();
    CoreWebView2Environment local;
    WebView2 lyra;
    bool scanning, lyraVisible, lyraPlaying;
    MessageData bounds;
    string folder = "";

    public PlayerWindow()
    {
        words=new OfflineLyrics((file,text,status)=>Tell(new{type="words",file,text,status}));
        Text = "Auralis Test";
        BackColor = Color.FromArgb(14,17,22);
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        StartPosition = FormStartPosition.CenterScreen;
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(1180, 756);
        MinimumSize = new Size(840,566);
        ui.Dock = DockStyle.Fill;
        ui.DefaultBackgroundColor = BackColor;
        Controls.Add(ui);
        Shown += async (s,e) => {
            try { await OpenUI(); }
            catch (WebView2RuntimeNotFoundException err)
            {
                if (Program.Test) Program.Report(err);
                else if (MessageBox.Show("Auralis a besoin de Microsoft Edge WebView2. Ouvrir la page de téléchargement Microsoft ?", "Auralis", MessageBoxButtons.YesNo)==DialogResult.Yes)
                    External("https://developer.microsoft.com/microsoft-edge/webview2/");
                Close();
            }
            catch (Exception ex) { Program.Report(ex); Close(); }
        };
        FormClosing += (s,e) => {words.Cancel();if(sharing!=null)StopSharing();};
        Resize += (s,e) => LayoutLyra();
    }

    Form nativeMini;
    void OpenNativeMini()
    {
        if (nativeMini!=null && !nativeMini.IsDisposed) { nativeMini.Activate(); return; }
        var mini=new Form { Text="Auralis · Mini-lecteur", TopMost=true, ShowInTaskbar=false,
            FormBorderStyle=FormBorderStyle.FixedToolWindow, StartPosition=FormStartPosition.CenterScreen,
            ClientSize=new Size(340,100), BackColor=Color.FromArgb(22,28,37), ForeColor=Color.White };
        var label=new Label { Text="Aucun titre local", Location=new Point(12,10), Size=new Size(316,28),
            AutoEllipsis=true, ForeColor=Color.White };
        var buttons=new Button[3];
        var names=new[]{"Précédent","Lecture","Suivant"};
        var commands=new[]{"prev","toggle","next"};
        for (int i=0;i<3;i++) {
            var cmd=commands[i];
            var b=new Button { Text=names[i], Location=new Point(12+i*106,40), Size=new Size(100,28),
                Enabled=false, ForeColor=Color.Black, BackColor=Color.FromArgb(131,243,206) };
            b.Click+=async (sender,ev)=>{
                if (IsDisposed || ui.CoreWebView2==null || ui.Source==null || ui.Source.AbsoluteUri!=Site) return;
                try { await ui.CoreWebView2.ExecuteScriptAsync("window.auralisMiniCommand?.("+json.Serialize(cmd)+")"); }
                catch (InvalidOperationException) {}
            };
            buttons[i]=b;mini.Controls.Add(b);
        }
        var pin=new CheckBox { Text="Toujours au-dessus", ForeColor=Color.White, Checked=true,
            Location=new Point(12,72), AutoSize=true };
        pin.CheckedChanged+=(sender,ev)=>mini.TopMost=pin.Checked;
        mini.Controls.Add(label);mini.Controls.Add(pin);
        var poll=new System.Windows.Forms.Timer { Interval=850 };
        bool reading=false;
        poll.Tick+=async (sender,ev)=>{
            if (reading || mini.IsDisposed || IsDisposed || ui.CoreWebView2==null || ui.Source==null || ui.Source.AbsoluteUri!=Site) return;
            reading=true;
            try {
                var raw=await ui.CoreWebView2.ExecuteScriptAsync("window.auralisMiniState?.()");
                if (mini.IsDisposed || String.IsNullOrEmpty(raw) || raw=="null") return;
                var state=json.Deserialize<MiniState>(raw);
                label.Text=state.title;foreach(var b in buttons)b.Enabled=state.live;
                buttons[1].Text=state.playing?"Pause":"Lecture";
            } catch (InvalidOperationException) {}
            finally { reading=false; }
        };
        FormClosedEventHandler closeWithMain=(sender,ev)=>{if(!mini.IsDisposed)mini.Close();};
        FormClosed+=closeWithMain;
        mini.FormClosed+=(sender,ev)=>{poll.Stop();poll.Dispose();FormClosed-=closeWithMain;nativeMini=null;};
        nativeMini=mini;mini.Show();poll.Start();
    }
    public sealed class MiniState { public string title {get;set;} public bool live {get;set;} public bool playing {get;set;} }

    static void External(string url) { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
    static void BlockPopup(object sender, CoreWebView2NewWindowRequestedEventArgs e) { e.Handled = true; }
    void Restrict(CoreWebView2 core,bool localPage=false)
    {
        core.Settings.AreHostObjectsAllowed = false;
        core.Settings.AreDevToolsEnabled = false;
        core.Settings.IsZoomControlEnabled = false;
        core.Settings.IsStatusBarEnabled = false;
        core.Settings.AreDefaultContextMenusEnabled = false;
        core.NewWindowRequested += BlockPopup;
        core.DownloadStarting += (s,e) => e.Cancel = true;
        core.PermissionRequested += (s,e) => {
            e.State=CoreWebView2PermissionState.Deny;
            e.SavesInProfile=false;
            if(localPage && e.Uri==Site && e.PermissionKind==CoreWebView2PermissionKind.Microphone && !Program.Test){
                if(MessageBox.Show(this,"Écouter 6 secondes pour reconnaître un morceau local ?","Auralis · Micro",MessageBoxButtons.YesNo,MessageBoxIcon.Question)==DialogResult.Yes)
                    e.State=CoreWebView2PermissionState.Allow;
            }
        };
    }

    async Task OpenUI()
    {
        Program.Log("Starting WebView2");
        local = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Program.Home, "Player"));
        await ui.EnsureCoreWebView2Async(local);
        ui.AllowExternalDrop = false;
        var core = ui.CoreWebView2;
        Restrict(core,true);
        core.Settings.IsWebMessageEnabled = true;
        core.Settings.IsGeneralAutofillEnabled = false;
        core.Settings.IsPasswordAutosaveEnabled = false;
        core.NavigationStarting += (s,e) => e.Cancel = e.Uri != Site;
        core.AddWebResourceRequestedFilter(Site+"*",CoreWebView2WebResourceContext.All);
        core.WebResourceRequested += Resource;
        core.WebMessageReceived += Receive;
        core.Navigate(Site);
    }

    void Resource(object sender, CoreWebView2WebResourceRequestedEventArgs e)
    {
        var u = e.Request.Uri;
        const string headers = "\r\nX-Content-Type-Options: nosniff\r\nCache-Control: no-store";
        if (u == Site)
        {
            e.Response = local.CreateWebResourceResponse(new MemoryStream(html),200,"OK","Content-Type: text/html; charset=utf-8"+headers);
            return;
        }
        try
        {
            if (u.StartsWith(Site+"audio/", StringComparison.Ordinal))
            {
                string key = u.Substring((Site+"audio/").Length);
                var path = index.PathFor(key);
                if (path != null)
                {
                    var stream = File.Open(path,FileMode.Open,FileAccess.Read,FileShare.Read | FileShare.Delete);
                    e.Response = local.CreateWebResourceResponse(stream,200,"OK","Content-Type: "+MusicIndex.Mime(path)+"\r\nContent-Length: "+stream.Length+headers);
                    return;
                }
            }
            if (u.StartsWith(Site+"art/", StringComparison.Ordinal))
            {
                var art = index.Cover(u.Substring((Site+"art/").Length));
                if (art!=null)
                {
                    e.Response = local.CreateWebResourceResponse(new MemoryStream(art),200,"OK","Content-Type: "+(art[0]==137?"image/png":"image/jpeg")+headers);
                    return;
                }
            }
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        e.Response = local.CreateWebResourceResponse(new MemoryStream(),404,"Not found","Content-Type: text/plain"+headers);
    }

    void Tell(object value)
    {
        if (!IsDisposed && ui.CoreWebView2 != null) ui.CoreWebView2.PostWebMessageAsJson(json.Serialize(value));
    }

    async void Receive(object sender, CoreWebView2WebMessageReceivedEventArgs e)
    {
        if (e.Source != Site) return;
        try
        {
            var m = json.Deserialize<MessageData>(e.WebMessageAsJson);
            switch (m.cmd)
            {
                case "ready":
                    Program.Log("Local UI ready");
                    if(Program.Test)await OfflineLyrics.Verify();
                    if (File.Exists(folderPath)) folder = File.ReadAllText(folderPath);
                    Tell(new { type = "start", state = File.Exists(statePath) ? File.ReadAllText(statePath) : "", test = Program.Test });
                    if (Program.Test) folder = MusicIndex.Fixture(Program.Home);
                    if (folder.Length > 0) await Scan(folder);
                    break;
                case "folder":
                    if (scanning) break;
                    var choice = FolderPicker.Choose(this,folder);
                    if (choice!=null) await Scan(choice);
                    break;
                case "refresh": if (folder.Length>0) await Scan(folder); break;
                case "save":
                    if (m.data != null && m.data.Length < 24000000) Program.Save(statePath,m.data);
                    else Tell(new { type="notice", text="La bibliothèque est trop grande pour être enregistrée." });
                    break;
                case "mini": OpenNativeMini();break;
                case "pcState": ShareState(m.data);break;
                case "voice": await Voice(m.data);break;
                case "openUpdates": External(Releases);break;
                case "keyLoad": case "keySave": case "batchLyrics": case "readLyrics": case "checkVersion":
                    await Extended(m);break;
                case "words": await Lyrics(m);break;
                case "cancelWords": words.Cancel();break;
                case "forgetWords":
                    words.Clear();
                    Tell(new{type="erasedWords"});
                    break;
                case "share": await Share(m.data,m.ai); break;
                case "stopShare": StopSharing();break;
                case "ollama":
                    string hints="";
                    try{hints=await Task.Run(()=>Hints(m.data));}catch{}
                    Tell(new{type="hints",data=hints,query=m.data});break;
                case "export":
                    using (var dialog = new SaveFileDialog { Filter = "Playlists Auralis (*.json)|*.json", DefaultExt = "json", FileName = "Auralis-playlists.json" })
                    if (dialog.ShowDialog(this)==DialogResult.OK && Path.GetExtension(dialog.FileName).Equals(".json", StringComparison.OrdinalIgnoreCase))
                    {
                        File.WriteAllText(dialog.FileName,m.data,Program.Utf8);
                        Tell(new { type="notice", text="Playlists et favoris enregistrés au format JSON." });
                    }
                    break;
                case "layout": bounds = m; LayoutLyra(); break;
                case "showLyra": await OpenLyra(); break;
                case "hideLyra": lyraVisible=false; if (lyra!=null) lyra.Hide(); break;
                case "reloadLyra": if (lyra?.CoreWebView2 != null) lyra.CoreWebView2.Navigate(LyraUrl); else await OpenLyra(); break;
                case "closeLyra": CloseLyra(); break;
                case "playLocal": if (lyraPlaying) CloseLyra(); break;
                case "store": External(Store); break;
                case "browser": External(LyraUrl); break;
                case "test":
                    if (Program.Test)
                    {
                        Program.Log(m.data);
                        await Task.Delay(350);
                        using (var file = File.Create(Path.Combine(Program.Output, "preview.png")))
                            await ui.CoreWebView2.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png,file);
                        if (m.data == "PASS" && File.Exists(statePath))
                        {
                            OpenNativeMini();
                            if (nativeMini==null || !nativeMini.Visible || !nativeMini.TopMost)
                                throw new InvalidOperationException("Mini-player did not open topmost.");
                            nativeMini.Close();
                            Program.Log("Native topmost mini-player opened and closed.");
                            Program.Log("WAV and MP3 decoded. ID3, collections, data export and profile checks passed.");
                            Program.Result=0;
                        }
                        Close();
                    }
                    break;
            }
        }
        catch (Exception err)
        {
            if (Program.Test) Program.Report(err);
            else Tell(new { type="notice", text="Impossible de terminer cette action. Vérifie le dossier et l’espace disponible." });
        }
    }

    async Task Scan(string path)
    {
        if (scanning) return;
        scanning = true;
        Tell(new { type="scanning", count=0 });
        try
        {
            var next = new MusicIndex();
            var progress = new Progress<int>(n => Tell(new { type="scanning", count=n }));
            await Task.Run(()=>next.Read(path, progress));
            if (IsDisposed) return;
            if(sharing!=null)StopSharing();
            Program.Save(folderPath,path);
            index = next;
            folder = path;
            Program.Log("Indexed "+index.Tracks.Count+" file(s)");
            Tell(new { type="library", name=new DirectoryInfo(path).Name, tracks=index.Tracks, skipped=index.Skipped });
        }
        catch (Exception err)
        {
            if (Program.Test) Program.Report(err);
            else Tell(new { type="unavailable" });
        }
        finally { scanning=false; }
    }

    void LayoutLyra()
    {
        if (lyra==null || bounds==null || ClientSize.Width<1 || ClientSize.Height<1) return;
        int w=ClientSize.Width, h=ClientSize.Height;
        lyra.Bounds=Rectangle.FromLTRB((int)Math.Round(bounds.left*w),(int)Math.Round(bounds.top*h),(int)Math.Round(bounds.right*w),(int)Math.Round(bounds.bottom*h));
        if (lyraVisible) { lyra.Show(); lyra.BringToFront(); }
    }

    void CloseLyra()
    {
        var w=lyra;
        lyra=null;
        w?.Dispose();
        lyraPlaying=false;
        Tell(new {type="online", playing=false, closed=true});
    }

    static bool IsLyra(string url)
    {
        Uri u;
        return Uri.TryCreate(url,UriKind.Absolute,out u) && u.Scheme=="https" && u.Host=="listen.lyramusic.app" && u.IsDefaultPort && u.UserInfo.Length==0;
    }

    async Task OpenLyra()
    {
        lyraVisible=true;
        if (lyra != null) { LayoutLyra(); return; }
        var view = new WebView2 { DefaultBackgroundColor = BackColor, Visible=false };
        lyra=view;
        Controls.Add(view);
        LayoutLyra();
        try
        {
            var env = await CoreWebView2Environment.CreateAsync(null,Path.Combine(Program.Home,"Lyra"));
            if (view!=lyra) return;
            await view.EnsureCoreWebView2Async(env);
            if (view!=lyra) return;
            var web=view.CoreWebView2;
            Restrict(web);
            view.AllowExternalDrop=false;
            web.Settings.IsWebMessageEnabled=false;
            web.Settings.IsPasswordAutosaveEnabled=false;
            web.Settings.IsGeneralAutofillEnabled=false;
            web.NewWindowRequested -= BlockPopup;
            web.NewWindowRequested += (s,e) => {
                e.Handled=true;
                if (IsLyra(e.Uri)) web.Navigate(e.Uri);
                else Tell(new {type="externalLogin"});
            };
            web.NavigationStarting += (s,e) => {
                if (!IsLyra(e.Uri)) { e.Cancel=true; Tell(new {type="externalLogin"}); }
            };
            web.NavigationCompleted += (s,e) => {
                if (view==lyra && !e.IsSuccess && e.WebErrorStatus!=CoreWebView2WebErrorStatus.OperationCanceled)
                {
                    CloseLyra();
                    Tell(new {type="notice",text="Lyra est indisponible. Vérifie ta connexion Internet."});
                }
            };
            web.IsDocumentPlayingAudioChanged += (s,e) => {
                if (view!=lyra) return;
                lyraPlaying=web.IsDocumentPlayingAudio;
                Tell(new {type="online", playing=lyraPlaying, closed=false});
            };
            if (Program.Test)
            {
                if (web.Settings.IsWebMessageEnabled || web.Settings.AreHostObjectsAllowed || env.UserDataFolder==local.UserDataFolder
                    || !IsLyra(LyraUrl) || IsLyra("https://listen.lyramusic.app.example.invalid/") || !view.Visible || view.Width<300)
                    throw new Exception("Invalid second profile or layout");
                Program.Log("Isolated WebView2 initialized. Native bridge disabled. No remote login.");
                Tell(new {type="isolationPassed"});
                return;
            }
            web.Navigate(LyraUrl);
        }
        catch (Exception err)
        {
            if (Program.Test) { Program.Report(err); return; }
            if (view==lyra) { CloseLyra(); Tell(new {type="notice", text="Impossible d’ouvrir Lyra. Réessaie ou utilise le navigateur."}); }
        }
    }
}
