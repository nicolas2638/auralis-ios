import SwiftUI
import AVFoundation
import MediaPlayer
import JavaScriptCore

final class Player:NSObject,ObservableObject {
    let touch = MusicTouch()
    @Published var queue=[Song]()
    @Published var position=0
    @Published var current:Song?
    @Published var playing=false
    @Published var elapsed=0.0
    @Published var duration=0.0
    @Published var repeatMode=0
    @Published var issue:String?
    @Published var bpm=0.0
    @Published var recent=UserDefaults.standard.stringArray(forKey:"recent") ?? []
    var automix=true {didSet{if !automix{endFade()}}}
    var maxFade:Double {let value=UserDefaults.standard.double(forKey:"seconds");return value>0 ? value:10}
    private var audio:Deck?,tail:Deck?,network:AVPlayer?
    private var tick:Timer?
    private var counter=0
    private var resumeAfterCall=false
    @Published var log=Journal.read()
    @Published var sleepUntil:Date?
    private var sleepTimer:Timer?
    private var startRate=1.0
    private var overlapSeconds=0.0
    private var analyzing=Set<String>()
    private var lastTick=0.0,partial=0.0
    private var savedTime:TimeInterval=0
    private var plan:JSValue?
    private let js=JSContext()!
    private var fade=0.0
    private let session=AVAudioSession.sharedInstance()
    private var artwork:MPMediaItemArtwork?
    // Only the active audio source should own the lock-screen transport controls.
    var onNativeStart:(()->Void)?
    var onLiveTick: (() -> Void)?
    var onLiveEnd: (() -> Void)?
    var onLocalPlay:((Song)->Void)?
    private var commands:[(MPRemoteCommand,Any)]=[]
    private(set) var hasWebAudio=false
    override init(){
        super.init()
        touch.onSystemChange = { [weak self] in self?.info() }
        if let url=Bundle.main.url(forResource:"Automix",withExtension:"txt"),let code=try? String(contentsOf:url,encoding:.utf8){
            js.evaluateScript(code);plan=js.evaluateScript("transition")
        }
        try? session.setCategory(.playback,mode:.default)
        installControls()
        let nc=NotificationCenter.default
        nc.addObserver(self,selector:#selector(interrupt),name:AVAudioSession.interruptionNotification,object:session)
        nc.addObserver(self,selector:#selector(route),name:AVAudioSession.routeChangeNotification,object:session)
        nc.addObserver(self,selector:#selector(finished),name:.AVPlayerItemDidPlayToEndTime,object:nil)
        nc.addObserver(self,selector:#selector(failed),name:.AVPlayerItemFailedToPlayToEndTime,object:nil)
    }
    private func installControls(){
        guard commands.isEmpty else{return}
        let center=MPRemoteCommandCenter.shared()
        func bind(_ command:MPRemoteCommand,_ action:@escaping(Player)->Void){
            let handle=command.addTarget{[weak self] _ in
                DispatchQueue.main.async{if let self,!self.hasWebAudio{action(self)}}
                return .success
            }
            commands.append((command,handle))
        }
        bind(center.playCommand){$0.resume()}
        bind(center.pauseCommand){$0.pause()}
        bind(center.togglePlayPauseCommand){$0.toggle()}
        bind(center.nextTrackCommand){$0.next()}
        bind(center.previousTrackCommand){$0.previous()}
        let seekHandle=center.changePlaybackPositionCommand.addTarget{[weak self] event in
            guard let e=event as? MPChangePlaybackPositionCommandEvent else{return .commandFailed}
            DispatchQueue.main.async{if let self,!self.hasWebAudio{self.seek(e.positionTime)}}
            return .success
        }
        commands.append((center.changePlaybackPositionCommand,seekHandle))
    }
    func yieldToWeb(){
        guard !hasWebAudio else{return}
        hasWebAudio=true
        onLiveEnd?()
        resumeAfterCall=false
        if playing {pause()}
        for (command,token) in commands {command.removeTarget(token)}
        commands.removeAll()
        if current != nil {MPNowPlayingInfoCenter.default().nowPlayingInfo=nil}
    }
    func releaseWeb(){
        guard hasWebAudio else{return}
        hasWebAudio=false
        installControls()
        info()
    }
    deinit{
        for (command,token) in commands {command.removeTarget(token)}
        tick?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
    @objc func interrupt(_ event:Notification) {
        let type=event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        let flags=event.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        DispatchQueue.main.async {
            if type==AVAudioSession.InterruptionType.began.rawValue {self.resumeAfterCall=self.playing;self.pause()}
            else if self.resumeAfterCall && AVAudioSession.InterruptionOptions(rawValue:flags).contains(.shouldResume){self.resume()}
        }
    }
    @objc func route(_ e:Notification){
        if e.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue{
            DispatchQueue.main.async{self.pause()}
        }
    }
    @objc func finished(_ e:Notification){
        DispatchQueue.main.async{if self.playing,!self.hasWebAudio,let item=e.object as? AVPlayerItem,item === self.network?.currentItem{self.next(auto:true)}}
    }
    @objc func failed(_ e:Notification){
        DispatchQueue.main.async{if let item=e.object as? AVPlayerItem,item === self.network?.currentItem{self.pause();self.issue="Le service ne peut pas lire ce titre."}}
    }
    func play(_ songs:[Song],from t:Song?=nil,shuffle:Bool=false){
        let candidates=songs.filter{$0.playable}
        guard !candidates.isEmpty else {issue="Ajoute les fichiers audio de cette sélection.";return}
        queue=shuffle ? candidates.shuffled():candidates
        start(queue.firstIndex{$0.id==t?.id} ?? 0)
    }
    func append(_ song:Song,first:Bool=false){
        if current==nil{play([song]);return}
        queue.insert(song,at:first ? min(position+1,queue.count):queue.count)
    }
    func shuffleRest(){
        if position+1<queue.count{queue[(position+1)...].shuffle()}
    }
    func applySound(){
        if let t=current {
            let gain=log.normalize ? (log.analysis[t.id]?.gain ?? 1):1
            audio?.configure(log.eq,level:gain)
        }
        log.save()
    }
    func checkpoint(){
        if let t=current,let deck=audio{
            log.last=t.id;log.offset=deck.currentTime
        }
        log.save()
    }
    func clearLog(){
        log.seconds=[:];log.counts=[:];recent=[]
        UserDefaults.standard.removeObject(forKey:"recent");log.save()
    }
    func restart(_ song:Song,library:[Song]){
        let value=log.offset
        play(library,from:song)
        if current?.id==song.id{seek(value);checkpoint()}
    }
    func sleep(_ minutes:Int){
        sleepTimer?.invalidate();sleepUntil=nil
        guard minutes>0 else{return}
        sleepUntil=Date().addingTimeInterval(Double(minutes*60))
        sleepTimer=Timer.scheduledTimer(withTimeInterval:Double(minutes*60),repeats:false){[weak self] _ in self?.finishSleep()}
    }
    func finishSleep(){
        sleepTimer?.invalidate();sleepUntil=nil;resumeAfterCall=false
        if !hasWebAudio && playing {pause();onLiveEnd?()}
    }
    private func analyze(_ t:Song){
        guard let url=t.localURL,log.analysis[t.id]?.phase==nil,analyzing.insert(t.id).inserted else{return}
        DispatchQueue.global(qos:.utility).async{[weak self] in
            let result=SoundPrint.scan(url)
            DispatchQueue.main.async{
                guard let self else{return}
                self.analyzing.remove(t.id)
                if let result {
                    self.log.analysis[t.id]=result
                    if self.current?.id==t.id,t.bpm==0{self.bpm=result.bpm}
                    self.applySound()
                }
            }
        }
    }
    private func start(_ n:Int,overlap:Double=0){
        guard queue.indices.contains(n) else{return}
        let song=queue[n]
        do{
            try session.setActive(true)
            var local:Deck?, stream:AVPlayer?
            if let url=song.localURL {
                let p=try Deck(url)
                p.finished={ [weak self,weak p] in
                    guard let self,let p else{return}
                    if p === self.tail {self.tail=nil}
                    if p === self.audio && self.playing && !self.hasWebAudio{self.next(auto:true)}
                }
                local=p
            } else if let url=song.stream {stream=AVPlayer(url:url)}
            else {throw Message("Ce titre attend son fichier audio.")}
            touch.halt()
            endFade()
            if overlap>0 {
                tail=audio;overlapSeconds=overlap
                startRate=1
                if overlap>=1.2,let a=log.analysis[current?.id ?? ""],let b=log.analysis[song.id]{
                    startRate=js.objectForKeyedSubscript("beatRate")?.call(withArguments:[mixInfo(a),mixInfo(b)])?.toDouble() ?? 1
                }
                local?.mix(12,startRate)
                local?.node.volume=0
            } else {audio?.stop()}
            network?.pause();network=stream;audio=local
            issue=nil;position=n;current=song;elapsed=0;duration=local?.duration ?? song.duration
            artwork=nil;bpm=song.bpm;fade=0
            touch.selectFile(song.localURL)
            partial=0
            if local != nil {
                if bpm==0{bpm=log.analysis[song.id]?.bpm ?? 0}
                applySound();analyze(song)
                if let next=upcoming,automix {analyze(queue[next])}
            }
            if let cover=song.cover,let art=UIImage(contentsOfFile:Library.storage.appendingPathComponent(cover).path){
                artwork=MPMediaItemArtwork(boundsSize:art.size){_ in art}
            }
            recent=[song.id]+recent.filter{$0 != song.id}.prefix(99)
            UserDefaults.standard.set(recent,forKey:"recent")
            resume()
            if playing && local != nil{
                log.counts[song.id,default:0]+=1;checkpoint()
                var now=song
                if duration>0{now.duration=duration}
                onLocalPlay?(now)
            }
        }catch{
            if overlap>0{fade=0;automix=false}
            else {pause()}
            issue="Lecture impossible · \(song.display)\n"+error.localizedDescription
        }
    }
    private func mixInfo(_ a:SoundPrint)->[String:Double]{["bpm":a.bpm,"phase":a.phase ?? -1]}
    private func endFade(){tail?.stop();tail=nil;overlapSeconds=0;audio?.node.volume=1;audio?.mix(0)}
    func pause(){touch.halt();checkpoint();audio?.pause();network?.pause();endFade();playing=false;tick?.invalidate();tick=nil;info()}
    func toggle(){if playing{pause()}else{resume()}}
    func resume(){
        guard current != nil else{return}
        onNativeStart?()
        releaseWeb()
        do{try session.setActive(true)}catch{issue=error.localizedDescription;return}
        if let audio {playing=audio.play()}
        else if let network {network.play();playing=true}
        if !playing {issue="Ce fichier audio ne peut pas être lu.";return}
        tick?.invalidate()
        lastTick=ProcessInfo.processInfo.systemUptime
        let timer=Timer(timeInterval:0.05,repeats:true){[weak self] _ in self?.updateClock()}
        RunLoop.main.add(timer,forMode:.common);tick=timer
        info()
    }
    func seek(_ value:Double){
        touch.halt()
        endFade()
        let time=max(0,min(value,duration))
        audio?.currentTime=time;network?.seek(to:CMTime(seconds:time,preferredTimescale:600));elapsed=time;info()
    }
    func previous(){
        if elapsed>4||position==0 {seek(0)}
        else{start(position-1)}
    }
    var upcoming:Int?{
        if position+1<queue.count{return position+1}
        return repeatMode==1 && !queue.isEmpty ? 0:nil
    }
    func next(auto:Bool=false){
        if auto&&repeatMode==2{start(position)}
        else if let n=upcoming{start(n)}
        else{pause();seek(0);onLiveEnd?()}
    }
    func select(_ n:Int){start(n)}
    func updateClock(){
        guard playing else{return}
        if let end=sleepUntil,Date()>=end{finishSleep();return}
        counter+=1
        if let p=audio{
            let time=p.currentTime
            if touch.enabled, p.isPlaying, let url = current?.localURL {
                let latency = min(0.45, max(0, p.node.outputPresentationLatency))
                touch.follow(url, at: max(0, time - latency), duration: duration, volume: p.node.volume)
            }
            if counter%6==0{elapsed=time;onLiveTick?()}
            if let t=current,p.isPlaying{
                let now=ProcessInfo.processInfo.systemUptime
                partial+=min(2,max(0,now-lastTick));lastTick=now
                if partial>=1{log.seconds[t.id,default:0]+=Int(partial);partial-=floor(partial)}
                if now-savedTime>=4{checkpoint();savedTime=now}
            }
            if overlapSeconds>0{
                let f=min(1,time/overlapSeconds)
                p.node.volume=Float(sin(.pi*f/2));tail?.node.volume=Float(cos(.pi*f/2))
                p.mix(12*max(0,1-2*f),1+(startRate-1)*min(1,2*(1-f)))
                tail?.mix(12*min(1,2*f))
                if f>=1{endFade()}
            }
            guard overlapSeconds==0,automix,repeatMode != 2,let next=upcoming,queue[next].file != nil,p.isPlaying else{return}
            if counter%10==0 || fade==0{
                let target=queue[next]
                let a=log.analysis[current?.id ?? ""],b=log.analysis[target.id]
                let left:[String:Double]=["duration":duration,"bpm":bpm,"tone":Double(a?.tone ?? -1)]
                let right:[String:Double]=["duration":target.duration,"bpm":target.bpm>0 ? target.bpm:(b?.bpm ?? 0),"tone":Double(b?.tone ?? -1)]
                let res=plan?.call(withArguments:[left,right])
                fade=min(maxFade,res?.forProperty("seconds")?.toDouble() ?? 0)
                if let a,let b{
                    fade=js.objectForKeyedSubscript("alignedFade")?.call(withArguments:[fade,duration,mixInfo(a),mixInfo(b)])?.toDouble() ?? fade
                }
            }
            let left=duration-time
            if left>0.15 && left<=fade {start(next,overlap:left)}
        }else if counter%6==0,let network {
            if network.currentItem?.status == .failed {pause();issue="Ce titre en ligne est indisponible.";return}
            if let d=network.currentItem?.duration.seconds,d.isFinite,d>0 {duration=d}
            if network.currentTime().seconds.isFinite{elapsed=network.currentTime().seconds}
        }
    }
    func info(){
        guard !hasWebAudio,let song=current else{return}
        var props:[String:Any]=[MPMediaItemPropertyTitle:song.display,MPMediaItemPropertyArtist:song.artist,MPMediaItemPropertyAlbumTitle:song.album,MPMediaItemPropertyPlaybackDuration:duration,MPNowPlayingInfoPropertyElapsedPlaybackTime:elapsed,MPNowPlayingInfoPropertyPlaybackRate:playing ? 1:0]
        if #available(iOS 18.0, *), let code = touch.systemCode {
            props[MPNowPlayingInfoPropertyInternationalStandardRecordingCode] = code
        }
        if let artwork{props[MPMediaItemPropertyArtwork]=artwork}
        MPNowPlayingInfoCenter.default().nowPlayingInfo=props
        onLiveTick?()
    }
}
