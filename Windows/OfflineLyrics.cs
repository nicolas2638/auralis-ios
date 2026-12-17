using System;
using System.IO;
using System.Net;
using System.Text;
using System.Linq;
using System.Globalization;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Collections.Generic;
using System.Web.Script.Serialization;

// All state mutations and writes run on the WinForms thread. Only the HTTP
// request and candidate scoring use the worker. No audio or file ID goes out.
internal sealed class OfflineLyrics
{
    internal sealed class Candidate
    {
        public string trackName {get;set;}
        public string name {get;set;}
        public string artistName {get;set;}
        public string syncedLyrics {get;set;}
        public string plainLyrics {get;set;}
        public double? duration {get;set;}
        public bool? instrumental {get;set;}
    }
    internal sealed class Entry
    {
        public string text {get;set;}
        public long retry {get;set;}
    }
    internal const string Missing = "Aucune version fiable trouvée. Réessaie ou importe un fichier LRC.";
    readonly string folder = Path.Combine(Program.Home,"LRCLIB");
    readonly SemaphoreSlim gate = new SemaphoreSlim(1,1);
    readonly Func<string,string,Candidate[]> search;
    readonly Action<string,string,string> result;
    readonly JavaScriptSerializer json = new JavaScriptSerializer {MaxJsonLength=4194304};
    DateTime earliest,blocked;
    int generation;
    static readonly Regex stamps = new Regex(@"\[\d{1,3}:[0-5]?\d(?:[.,]\d{1,3})?\]");
    internal OfflineLyrics(Action<string,string,string> callback, Func<string,string,Candidate[]> fetch = null)
    {
        result=callback;
        search=fetch ?? new Func<string,string,Candidate[]>(Fetch);
    }
    internal void Cancel(){ generation++; }
    internal void Clear()
    {
        Cancel();
        if (Directory.Exists(folder)) Directory.Delete(folder,true);
    }
    static string Key(string value)
    {
        var letters=Regex.Replace((value??"").ToLowerInvariant().Normalize(NormalizationForm.FormD),@"\p{M}","");
        return Regex.Replace(letters,@"[^\p{L}\p{N}]+"," ").Trim();
    }
    static string Select(Candidate[] rows, string title, string artist, double sec)
    {
        string wanted=Key(title), author=Key(artist), best="";
        if(wanted=="")return "";
        var artists=new HashSet<string>();
        double score=Double.NegativeInfinity;
        foreach(var c in rows)
        {
            if(c==null || c.instrumental==true || Key(c.trackName??c.name)!=wanted)continue;
            var name=Key(c.artistName);
            if(author!="" && author!=name)continue;
            bool known=sec>0 && c.duration.GetValueOrDefault()>0;
            double gap=known?Math.Abs(c.duration.Value-sec):0;
            if(gap>7 || (author=="" && (!known || gap>2 || name=="")))continue;
            artists.Add(name);
            var synced=(c.syncedLyrics??"").Trim();
            bool timed=stamps.IsMatch(synced) && stamps.Replace(synced,"").Trim().Length>0;
            var text=timed?synced:(c.plainLyrics??"").Trim();
            if(text=="" || Program.Utf8.GetByteCount(text)>250000)continue;
            double points=(timed?20:0)+(known?8-gap:0);
            if(points>score){best=text;score=points;}
        }
        return author=="" && artists.Count!=1 ? "" : best;
    }
    sealed class Throttled : Exception
    {
        internal readonly DateTime Until;
        internal Throttled(string after)
        {
            int s; DateTimeOffset when;
            if(Int32.TryParse(after,out s))Until=DateTime.UtcNow.AddSeconds(Math.Max(1,s));
            else if(DateTimeOffset.TryParse(after,CultureInfo.InvariantCulture,DateTimeStyles.AssumeUniversal,out when))Until=when.UtcDateTime;
            else Until=DateTime.UtcNow.AddMinutes(2);
        }
    }
    static Candidate[] Fetch(string title,string artist)
    {
        if(Program.Test)throw new InvalidOperationException("Network disabled in self-test");
        string url="https://lrclib.net/api/search?track_name="+Uri.EscapeDataString(title);
        if(artist!="")url+="&artist_name="+Uri.EscapeDataString(artist);
        ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
        var q=(HttpWebRequest)WebRequest.Create(url);
        q.Accept="application/json";
        q.UserAgent="Auralis v5.0.0 (https://github.com/nicolas2638/auralis-ios)";
        q.AllowAutoRedirect=false;
        q.Timeout=14000; q.ReadWriteTimeout=14000;
        q.CachePolicy=new System.Net.Cache.RequestCachePolicy(System.Net.Cache.RequestCacheLevel.NoCacheNoStore);
        q.AutomaticDecompression=DecompressionMethods.GZip|DecompressionMethods.Deflate;
        try
        {
            using(var res=(HttpWebResponse)q.GetResponse())
            using(var stream=res.GetResponseStream())
            using(var bytes=new MemoryStream())
            {
                if(res.StatusCode!=HttpStatusCode.OK)throw new IOException();
                var buffer=new byte[16384];
                int n;
                while((n=stream.Read(buffer,0,buffer.Length))>0)
                {
                    if(bytes.Length+n>4194304)throw new IOException();
                    bytes.Write(buffer,0,n);
                }
                var parser=new JavaScriptSerializer{MaxJsonLength=4194304};
                return parser.Deserialize<Candidate[]>(Program.Utf8.GetString(bytes.ToArray()))??throw new IOException();
            }
        }
        catch(WebException e)
        {
            using(var res=e.Response as HttpWebResponse)
            {
                if(res!=null && (int)res.StatusCode==429)throw new Throttled(res.Headers["Retry-After"]);
            }
            throw;
        }
    }
    internal string Cached(string file)
    {
        var path=Path.Combine(folder,file+".json");
        if(!File.Exists(path))return "";
        try{return json.Deserialize<Entry>(File.ReadAllText(path,Program.Utf8))?.text??"";}catch{return "";}
    }
    bool Read(string file,string path,bool force)
    {
        if(!File.Exists(path))return false;
        Entry entry;
        try{entry=json.Deserialize<Entry>(File.ReadAllText(path,Program.Utf8));}
        catch{return false;}
        if(!String.IsNullOrWhiteSpace(entry?.text))
        {
            result(file,entry.text,"LRCLIB · Disponible hors ligne");
            return true;
        }
        if(!force && entry!=null && entry.retry>DateTime.UtcNow.Ticks)
        {
            result(file,"",Missing);return true;
        }
        return false;
    }
    internal async Task Lookup(TrackInfo t,double seconds,bool online,bool force)
    {
        if(t==null || !Regex.IsMatch(t.file??"", @"\A[a-f0-9]{64}\z"))return;
        var file=t.file;
        string path=Path.Combine(folder,file+".json");
        if(Read(file,path,force))return;
        if(!online){result(file,"","Recherche automatique désactivée.");return;}
        string title=(t.title??"").Trim(),artist=(t.artist??"").Trim();
        if(title.Length<1 || title.Length>240 || artist.Length>220 || title.Contains("\\") || artist.Contains("\\"))
        {result(file,"","Vérifie le titre du morceau.");return;}
        double duration=seconds>0 && seconds<86400 ? seconds : t.duration;
        var stamp=++generation;
        await gate.WaitAsync();
        try
        {
            if(stamp!=generation || Read(file,path,force))return;
            if(blocked>DateTime.UtcNow){result(file,"","LRCLIB est occupé. Réessaie plus tard.");return;}
            var pause=earliest-DateTime.UtcNow;
            if(pause>TimeSpan.Zero)await Task.Delay(pause);
            if(stamp!=generation)return;
            earliest=DateTime.UtcNow.AddMilliseconds(1700);
            var text=await Task.Run(()=>Select(search(title,artist),title,artist,duration));
            if(stamp!=generation)return;
            var entry=new Entry{text=text,retry=text==""?DateTime.UtcNow.AddDays(1).Ticks:0};
            try
            {
                Directory.CreateDirectory(folder);
                Program.Save(path,json.Serialize(entry));
            }
            catch
            {
                result(file,text,text==""?Missing:"LRCLIB · Enregistrement impossible. Vérifie l’espace libre.");
                return;
            }
            result(file,text,text==""?Missing:"LRCLIB · Disponible hors ligne");
        }
        catch(Throttled limit)
        {
            blocked=limit.Until.AddMilliseconds(new Random().Next(500,2000));
            if(stamp==generation)result(file,"","LRCLIB est occupé. Réessaie plus tard.");
        }
        catch
        {
            if(stamp==generation)result(file,"","Recherche indisponible. Vérifie ta connexion puis réessaie.");
        }
        finally { gate.Release(); }
    }
    internal static async Task Verify()
    {
        var t=new TrackInfo{file=new string('a',64),artist="Démo",title="Test",duration=200};
        int calls=0;
        string seen="";
        Action<string,string,string> sink=(key,text,status)=>seen=text;
        var ok=new Candidate{trackName="Test",artistName="Demo",duration=199,syncedLyrics="[00:01.00]Test",plainLyrics="Test"};
        var bad=new Candidate{trackName="Test",artistName="Demo",duration=250,plainLyrics="Other version"};
        Func<string,string,Candidate[]> fake=(title,artist)=>{calls++;return new[]{bad,ok};};
        var fresh=new OfflineLyrics(sink,fake);
        await fresh.Lookup(t,200,false,false);
        if(calls!=0)throw new Exception("Opt-out");
        await fresh.Lookup(t,200,true,false);
        if(seen!=ok.syncedLyrics || calls!=1)throw new Exception("Initial lookup");
        var restart=new OfflineLyrics(sink,fake);
        seen="";
        await restart.Lookup(t,200,true,false);
        if(seen!=ok.syncedLyrics || calls!=1)throw new Exception("Cache not persistent");
        restart.Clear();
        seen="";
        await restart.Lookup(t,200,false,false);
        if(seen!="" || calls!=1)throw new Exception("Cache deletion");
        ok.syncedLyrics=null;
        if(Select(new[]{ok},"Test","Démo",200)!="Test" || Select(new[]{ok},"Test","Other",200)!="" ||
            Select(new[]{bad},"Test","Démo",200)!="")throw new Exception("Candidate filter");
        Program.Log("Lyrics: lookup, opt-out, plain fallback, persistent replay, matching and deletion passed.");
    }
}

internal sealed partial class PlayerWindow
{
    OfflineLyrics words;
    async Task Lyrics(MessageData m)
    {
        var track=index.Tracks.FirstOrDefault(x=>x.file==m.data);
        if(track==null)return;
        await words.Lookup(track,m.seconds,m.online && !Program.Test,m.force);
    }
}
