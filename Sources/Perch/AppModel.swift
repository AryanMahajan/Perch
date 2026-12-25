import Foundation

/// Everything that lives as long as the app, shared by the tabs and the closed notch.
final class AppModel {
    let tray: TrayStore
    let timer: FocusTimer
    let todos: TodoStore
    let music: MusicPlayer
    let clipboard: ClipboardStore
    let calendar: CalendarStore
    let levels: LevelsController

    init(tray: TrayStore = TrayStore(), timer: FocusTimer = FocusTimer(defaults: .standard), todos: TodoStore = TodoStore(),
         music: MusicPlayer = MusicPlayer(), clipboard: ClipboardStore = ClipboardStore(),
         calendar: CalendarStore = CalendarStore(), levels: LevelsController = LevelsController()) {
        self.tray = tray
        self.timer = timer
        self.todos = todos
        self.music = music
        self.clipboard = clipboard
        self.calendar = calendar
        self.levels = levels
    }

    /// In tab order. The first half goes left of the notch, the rest right.
    var modules: [PerchModule] {
        [.home, .system, .tray(tray), .focus(timer, todos: todos), 
         .music(music), .clipboard(clipboard), .calendar(calendar)]
    }
}
