//! lotus — a small, beautiful terminal music player.

mod app;
mod decode;
mod library;
mod player;
mod ui;

use std::error::Error;
use std::io::{self, Stdout};
use std::path::PathBuf;
use std::time::Duration;

use ratatui::backend::CrosstermBackend;
use ratatui::crossterm::event::{
    self, DisableMouseCapture, EnableMouseCapture, Event, KeyEventKind,
};
use ratatui::crossterm::execute;
use ratatui::crossterm::terminal::{
    disable_raw_mode, enable_raw_mode, EnterAlternateScreen, LeaveAlternateScreen,
};
use ratatui::Terminal;

use app::App;
use player::Player;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();

    // `lotus --check <file>...` fully decodes each file and reports what's wrong, then exits (no UI).
    // For diagnosing a song that won't play.
    if args.first().map(|a| a == "--check").unwrap_or(false) {
        if args.len() < 2 {
            eprintln!("usage: lotus --check <file> [<file>...]");
        }
        for path in &args[1..] {
            println!("{}\n  {}", path, decode::report(std::path::Path::new(path)));
        }
        return Ok(());
    }

    // the folder to play: an argument, else the system Music folder, else ~/Music
    let root = args
        .first()
        .map(PathBuf::from)
        .or_else(dirs::audio_dir)
        .or_else(|| dirs::home_dir().map(|h| h.join("Music")))
        .unwrap_or_else(|| PathBuf::from("."));

    let tracks = library::scan(&root);
    let player = Player::new()?;
    let mut app = App::new(tracks, player);

    let mut terminal = setup()?;
    let result = run(&mut terminal, &mut app);
    restore(&mut terminal)?;
    result
}

fn run(terminal: &mut Terminal<CrosstermBackend<Stdout>>, app: &mut App) -> Result<(), Box<dyn Error>> {
    terminal.draw(|f| ui::render(f, app))?;
    while app.running {
        // While a song is playing, wake twice a second to move the timeline. Otherwise sleep until
        // the next key or mouse event — an idle player then uses no CPU at all.
        let timeout = if app.player.playing() {
            Duration::from_millis(500)
        } else {
            Duration::from_secs(3600)
        };
        let mut dirty = false;
        if event::poll(timeout)? {
            // drain every queued event, then draw once — a stream of mouse-move events
            // shouldn't cause a redraw each
            loop {
                match event::read()? {
                    Event::Key(k) if k.kind == KeyEventKind::Press => {
                        app.key(k);
                        dirty = true;
                    }
                    Event::Mouse(m) => {
                        app.mouse(m);
                        dirty = true;
                    }
                    Event::Resize(_, _) => dirty = true,
                    _ => {}
                }
                if !event::poll(Duration::ZERO)? {
                    break;
                }
            }
        }
        let was_playing = app.player.playing();
        app.tick();
        // redraw on a change, and while playing so the timeline advances
        if dirty || was_playing || app.player.playing() {
            terminal.draw(|f| ui::render(f, app))?;
        }
    }
    Ok(())
}

fn setup() -> Result<Terminal<CrosstermBackend<Stdout>>, Box<dyn Error>> {
    enable_raw_mode()?;
    let mut out = io::stdout();
    execute!(out, EnterAlternateScreen, EnableMouseCapture)?;
    let terminal = Terminal::new(CrosstermBackend::new(out))?;
    Ok(terminal)
}

fn restore(terminal: &mut Terminal<CrosstermBackend<Stdout>>) -> Result<(), Box<dyn Error>> {
    disable_raw_mode()?;
    execute!(terminal.backend_mut(), LeaveAlternateScreen, DisableMouseCapture)?;
    terminal.show_cursor()?;
    Ok(())
}
