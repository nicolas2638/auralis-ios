import SwiftUI
import AVFoundation
import MediaPlayer
import JavaScriptCore

final class Player:NSObject,ObservableObject,AVAudioPlayerDelegate {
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
    private var audio:AVAudioPlayer?,tail:AVAudioPlayer?,network:AVPlayer?
    private var tick:Timer?
    private var counter=0
    private var resumeAfterCall=false
    private var tracker:JSValue?
    private var plan:JSValue?
    private let js=JSContext()!
    private var fade=0.0
    private let session=AVAudioSession.sharedInstance()
    private var artwork:MPMediaItemArtwork?
    // Only the active audio source should own the lock-screen transport controls.
    var onNativeStart:(()->Void)?
    private var commands:[(MPRemoteCommand,Any)]=[]
    private(set) var hasWebAudio=false
    override init(){
        super.init()
        if let url=Bundle.main.url(forResource:"Automix",withExtension:"txt"),let code=try? String(contentsOf:url,encoding:.utf8){
            js.evaluateScript(code);plan=js.evaluateScript("AuralisAutomix.plan")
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
    private func start(_ n:Int,overlap:Double=0){
        guard queue.indices.contains(n) else{return}
        let song=queue[n]
        do{
            try session.setActive(true)
            var local:AVAudioPlayer?, stream:AVPlayer?
            if let url=song.localURL {
                let p=try AVAudioPlayer(contentsOf:url)
                p.delegate=self;p.isMeteringEnabled=true
                guard p.prepareToPlay() else{throw Message("Format audio illisible.")}
                local=p
            } else if let url=song.stream {stream=AVPlayer(url:url)}
            else {throw Message("Ce titre attend son fichier audio.")}
            endFade()
            if overlap>0 {
                tail=audio;tail?.setVolume(0,fadeDuration:overlap)
                local?.volume=0
            } else {audio?.stop()}
            network?.pause();network=stream;audio=local
            issue=nil;position=n;current=song;elapsed=0;duration=local?.duration ?? song.duration
            artwork=nil;bpm=song.bpm;fade=0
            tracker=js.evaluateScript("AuralisAutomix.createBeatTracker()")
            if let cover=song.cover,let art=UIImage(contentsOfFile:Library.storage.appendingPathComponent(cover).path){
                artwork=MPMediaItemArtwork(boundsSize:art.size){_ in art}
            }
            recent=[song.id]+recent.filter{$0 != song.id}.prefix(39)
            UserDefaults.standard.set(recent,forKey:"recent")
            resume()
            if overlap>0{local?.setVolume(1,fadeDuration:overlap)}
        }catch{
            if overlap>0{fade=0;automix=false}
            else {pause()}
            issue="Lecture impossible · \(song.display)\n"+error.localizedDescription
        }
    }
    private func endFade(){tail?.stop();tail=nil;audio?.volume=1}
    func pause(){audio?.pause();network?.pause();endFade();playing=false;tick?.invalidate();tick=nil;info()}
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
        let timer=Timer(timeInterval:0.05,repeats:true){[weak self] _ in self?.updateClock()}
        RunLoop.main.add(timer,forMode:.common);tick=timer
        info()
    }
    func seek(_ value:Double){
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
        else{pause();seek(0)}
    }
    func select(_ n:Int){start(n)}
    func audioPlayerDidFinishPlaying(_ player:AVAudioPlayer,successfully flag:Bool){
        DispatchQueue.main.async{
            if player === self.tail {self.tail=nil}
            if player === self.audio && self.playing && !self.hasWebAudio{self.next(auto:true)}
        }
    }
    func updateClock(){
        guard playing else{return}
        counter+=1
        if let p=audio{
            let time=p.currentTime
            if counter%6==0{elapsed=time}
            guard automix,repeatMode != 2,let next=upcoming,queue[next].file != nil,p.isPlaying else{return}
            if current?.bpm==0{
                p.updateMeters()
                tracker?.invokeMethod("sample",withArguments:[time,pow(10.0,Double(p.averagePower(forChannel:0))/20)])
            }
            if counter%10==0 || fade==0{
                if let b=tracker?.forProperty("bpm")?.toDouble(),b.isFinite,b>0,b != bpm{bpm=b}
                let target=queue[next]
                let res=plan?.call(withArguments:[["duration":duration,"bpm":bpm],["duration":target.duration,"bpm":target.bpm]])
                fade=min(maxFade,res?.forProperty("seconds")?.toDouble() ?? 0)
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
        if let artwork{props[MPMediaItemPropertyArtwork]=artwork}
        MPNowPlayingInfoCenter.default().nowPlayingInfo=props
    }
}
