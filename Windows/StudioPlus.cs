using System;
using System.IO;
using System.Linq;
using System.Net;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Speech.Recognition;
using System.Windows.Forms;

internal sealed partial class PlayerWindow
{
    const string Releases="https://github.com/nicolas2638/auralis-ios/actions?query=branch%3Aauralis-5";
    bool hearing;
    sealed class VersionInfo{
        public int build{get;set;}
        public string version{get;set;}
    }
    static string UpdateInfo()
    {
        if(Program.Test)return "ok";
        ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
        var q=(HttpWebRequest)WebRequest.Create("https://raw.githubusercontent.com/nicolas2638/auralis-ios/auralis-5/version.json");
        q.UserAgent="Auralis v5.0.0 (https://github.com/nicolas2638/auralis-ios)";
        q.Timeout=9000;q.ReadWriteTimeout=9000;q.AllowAutoRedirect=false;
        q.CachePolicy=new System.Net.Cache.RequestCachePolicy(System.Net.Cache.RequestCacheLevel.NoCacheNoStore);
        using(var response=(HttpWebResponse)q.GetResponse())
        using(var reader=new StreamReader(response.GetResponseStream()))
        {
            var bytes=new char[2048];var n=reader.ReadBlock(bytes,0,bytes.Length);
            if(response.StatusCode!=HttpStatusCode.OK || n==0 || n>=2048)throw new IOException();
            var remote=new JavaScriptSerializer().Deserialize<VersionInfo>(new string(bytes,0,n));
            if(remote==null || remote.build<=0 || String.IsNullOrEmpty(remote.version))throw new IOException();
            return remote.build>500?remote.version:"ok";
        }
    }
    static string Dictate(string preferred)
    {
        if(Program.Test)return "";
        var all=SpeechRecognitionEngine.InstalledRecognizers();
        var languages=new[]{"fr","it","en"};
        var info=all.FirstOrDefault(e=>e.Culture.TwoLetterISOLanguageName==preferred)
             ??all.FirstOrDefault(e=>languages.Contains(e.Culture.TwoLetterISOLanguageName));
        if(info==null)return "install";
        string lang=info.Culture.TwoLetterISOLanguageName;
        var labels=lang=="it"?new[]{"riprendi","pausa","avanti","indietro","preferito"}:
            lang=="fr"?new[]{"lecture","pause","suivant","précédent","favori"}:
            new[]{"play","pause","next","previous","favorite"};
        using(var engine=new SpeechRecognitionEngine(info)){
            var grammar=new GrammarBuilder{Culture=info.Culture};
            grammar.Append(new Choices(labels));
            engine.LoadGrammar(new Grammar(grammar));
            engine.SetInputToDefaultAudioDevice();
            var result=engine.Recognize(TimeSpan.FromSeconds(5));
            if(result==null||result.Confidence<0.44)return "";
            int i=Array.FindIndex(labels,item=>String.Equals(result.Text,item,StringComparison.OrdinalIgnoreCase));
            return i<0?"":new[]{"play","pause","next","prev","fav"}[i];
        }
    }
    async Task Voice(string language)
    {
        if(hearing)return;
        hearing=true;
        try{
            string value=await Task.Run(()=>Dictate(language));
            Tell(new{type="voice",value});
        }catch{Tell(new{type="voice",value="install"});}
        finally{hearing=false;}
    }
    void ShareState(string data)
    {
        if(sharing==null || String.IsNullOrEmpty(data) || data.Length>4096)return;
        try{
            sharing.StandardInput.WriteLine(Convert.ToBase64String(Program.Utf8.GetBytes(data)));
            sharing.StandardInput.Flush();
        }catch{}
    }
    async Task Extended(MessageData m)
    {
        string value="";
        bool ok=true;
        try{
            if(m.cmd=="checkVersion")value=await Task.Run(UpdateInfo);
            else{
                var t=index.Tracks.FirstOrDefault(x=>x.file==m.data);
                if(t==null || !System.Text.RegularExpressions.Regex.IsMatch(t.file??"",@"\A[a-f0-9]{64}\z"))throw new IOException();
                var dir=Path.Combine(Program.Home,"Acoustic5");
                var path=Path.Combine(dir,t.file);
                if(m.cmd=="keyLoad"){
                    if(File.Exists(path))value=File.ReadAllText(path,Program.Utf8);
                }else if(m.cmd=="keySave"){
                    if(m.value==null || m.value.Length<90 || m.value.Length>23000)throw new IOException();
                    Directory.CreateDirectory(dir);
                    Program.Save(path,m.value);
                    value="ok";
                }else{
                    if(m.cmd=="batchLyrics"&&!Program.Test)
                       await words.Lookup(t,t.duration,true,false);
                    value=words.Cached(t.file);
                    if(m.cmd=="batchLyrics")value=value.Length>0?"yes":"";
                }
            }
        }catch{ok=false;}
        Tell(new{type="v5",ticket=m.ticket,ok,value});
    }
}
