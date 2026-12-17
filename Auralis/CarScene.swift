import UIKit
import CarPlay

// The OS dispatches this scene only to builds provisioned for CarPlay Audio.
@MainActor final class CarScene:NSObject,CPTemplateApplicationSceneDelegate {
    private weak var screen:CPInterfaceController?
    func templateApplicationScene(_ templateApplicationScene:CPTemplateApplicationScene,didConnect interfaceController:CPInterfaceController) {
        screen=interfaceController
        let library=Library.shared
        let dj=CPListItem(text:"DJ personnel",detailText:"Mix local")
        dj.handler={ [weak self] _,finish in
            library.player.play(library.dj())
            self?.nowPlaying();finish()
        }
        let favorites=CPListItem(text:"Favoris",detailText:nil)
        favorites.handler={ [weak self] _,finish in
            self?.show("Favoris",songs:library.available.filter{$0.favorite});finish()
        }
        let recent=CPListItem(text:"Historique",detailText:nil)
        recent.handler={ [weak self] _,finish in
            self?.show("Historique",songs:library.player.recent.compactMap{library.song($0)}.filter{$0.file != nil});finish()
        }
        let all=CPListItem(text:"Mes titres",detailText:nil)
        all.handler={ [weak self] _,finish in self?.show("Mes titres",songs:library.available);finish() }
        let root=CPListTemplate(title:"Auralis",sections:[CPListSection(items:[dj,favorites,recent,all])])
        interfaceController.setRootTemplate(root,animated:false,completion:nil)
    }
    func show(_ title:String,songs:[Song]){
        let items=songs.prefix(80).map{song -> CPListItem in
            let row=CPListItem(text:song.display,detailText:song.artist)
            row.handler={ [weak self] _,finish in
                Library.shared.player.play(songs,from:song);self?.nowPlaying();finish()
            }
            return row
        }
        let list=CPListTemplate(title:title,sections:[CPListSection(items:items)])
        list.emptyViewTitleVariants=["Aucun titre hors ligne"]
        screen?.pushTemplate(list,animated:true,completion:nil)
    }
    func nowPlaying(){screen?.pushTemplate(CPNowPlayingTemplate.shared,animated:true,completion:nil)}
    func templateApplicationScene(_ templateApplicationScene:CPTemplateApplicationScene,didDisconnectInterfaceController interfaceController:CPInterfaceController){screen=nil}
}
