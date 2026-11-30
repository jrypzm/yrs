//! What's on screen and what the keyboard and mouse do to it.

use std::time::Duration;

use ratatui::crossterm::event::{KeyCode, KeyEvent, KeyModifiers, MouseButton, MouseEvent, MouseEventKind};
use ratatui::layout::Rect;

use crate::library::{self, Track};
use crate::player::Player;

pub struct App {
    pub tracks: Vec<Track>,
    pub player: Player,
    /// Type anything to search; empty means the whole library is shown.
    pub query: String,
    /// Indices into `tracks` currently shown — the whole library, or the search matches.
    pub view: Vec<usize>,
    /// Selected row, hovered row, and scroll — all positions within `view`.
    pub selected: usize,
    pub hovered: Option<usize>,
    pub offset: usize,
    pub running: bool,
    pub dragging: bool,
    /// A line shown in the player bar — e.g. why a song the user picked wouldn't play.
    pub message: Option<String>,

    // captured by the renderer each frame so the mouse can hit-test against it
    pub list: Rect,
    pub rows: usize,
    pub timeline: Rect,
}

impl App {
    pub fn new(tracks: Vec<Track>, player: Player) -> Self {
        let view: Vec<usize> = (0..tracks.len()).collect();
        Self {
            tracks,
            player,
            query: String::new(),
            view,
            selected: 0,
            hovered: None,
            offset: 0,
            running: true,
            dragging: false,
            message: None,
            list: Rect::default(),
            rows: 0,
            timeline: Rect::default(),
        }
    }

    // MARK: search

    fn rebuild_view(&mut self) {
        self.view = matching(&self.tracks, &self.query);
    }

    fn on_query_change(&mut self) {
        self.rebuild_view();
        self.selected = 0;
        self.offset = 0;
        self.hovered = None;
        self.message = None;
    }

    // MARK: playing

    /// Start `tracks[ti]`, stepping over any file that can't play.
    fn play_track(&mut self, start: usize) {
        let mut ti = start;
        while ti < self.tracks.len() {
            let path = self.tracks[ti].path.clone();
            let (label, duration) = library::details(&path);
            if self.player.play(ti, &path, label, duration).is_ok() {
                if let Some(vi) = self.view.iter().position(|&x| x == ti) {
                    self.selected = vi;
                    self.ensure_visible();
                }
                return;
            }
            ti += 1;
        }
    }

    /// Play the row at view position `vi` — exactly that song, saying why if it won't play
    /// rather than silently skipping to another one.
    fn play_view(&mut self, vi: usize) {
        if let Some(&ti) = self.view.get(vi) {
            self.selected = vi;
            self.ensure_visible();
            let path = self.tracks[ti].path.clone();
            let (label, duration) = library::details(&path);
            match self.player.play(ti, &path, label, duration) {
                Ok(()) => self.message = None,
                Err(e) => self.message = Some(format!("✕  {e}")),
            }
        }
    }

    /// Called every loop: hand over to the next song when one ends.
    pub fn tick(&mut self) {
        if self.player.finished() {
            match self.player.current {
                Some(c) if c + 1 < self.tracks.len() => self.play_track(c + 1),
                _ => self.player.current = None,
            }
        }
    }

    // MARK: moving around (positions within `view`)

    fn move_sel(&mut self, delta: isize) {
        if self.view.is_empty() {
            return;
        }
        let last = self.view.len() as isize - 1;
        self.selected = (self.selected as isize + delta).clamp(0, last) as usize;
        self.ensure_visible();
    }

    fn ensure_visible(&mut self) {
        if self.rows == 0 {
            return;
        }
        if self.selected < self.offset {
            self.offset = self.selected;
        } else if self.selected >= self.offset + self.rows {
            self.offset = self.selected + 1 - self.rows;
        }
    }

    fn scroll(&mut self, delta: isize) {
        let max = self.view.len().saturating_sub(self.rows) as isize;
        self.offset = (self.offset as isize + delta).clamp(0, max.max(0)) as usize;
    }

    /// The view position under the cursor, if any.
    fn row_at(&self, x: u16, y: u16) -> Option<usize> {
        let a = self.list;
        if a.width == 0 || a.height == 0 {
            return None;
        }
        if x < a.x || x >= a.x + a.width || y < a.y || y >= a.y + a.height {
            return None;
        }
        let idx = self.offset + (y - a.y) as usize;
        (idx < self.view.len()).then_some(idx)
    }

    fn in_timeline(&self, x: u16, y: u16) -> bool {
        let t = self.timeline;
        t.width > 0 && x >= t.x && x < t.x + t.width && y >= t.y && y < t.y + t.height
    }

    fn seek_to_x(&mut self, x: u16) {
        if self.timeline.width == 0 || self.player.duration == Duration::ZERO {
            return;
        }
        let rel = x.saturating_sub(self.timeline.x) as f64;
        let frac = (rel / self.timeline.width.max(1) as f64).clamp(0.0, 1.0);
        self.player.seek(self.player.duration.mul_f64(frac));
    }

    // MARK: input

    pub fn key(&mut self, k: KeyEvent) {
        let ctrl = k.modifiers.contains(KeyModifiers::CONTROL);
        let alt = k.modifiers.contains(KeyModifiers::ALT);
        match k.code {
            KeyCode::Char('c') if ctrl => self.running = false,
            KeyCode::Char(' ') => self.player.toggle(),
            // just start typing — it searches
            KeyCode::Char(c) if !ctrl && !alt => {
                self.query.push(c);
                self.on_query_change();
            }
            KeyCode::Backspace => {
                self.query.pop();
                self.on_query_change();
            }
            KeyCode::Esc => {
                if self.query.is_empty() {
                    self.running = false;
                } else {
                    self.query.clear();
                    self.on_query_change();
                }
            }
            KeyCode::Enter => {
                let s = self.selected;
                self.play_view(s);
            }
            KeyCode::Down => self.move_sel(1),
            KeyCode::Up => self.move_sel(-1),
            KeyCode::PageDown => self.move_sel(self.rows.max(1) as isize),
            KeyCode::PageUp => self.move_sel(-(self.rows.max(1) as isize)),
            KeyCode::Home => {
                self.selected = 0;
                self.ensure_visible();
            }
            KeyCode::End => {
                self.selected = self.view.len().saturating_sub(1);
                self.ensure_visible();
            }
            KeyCode::Right => self.player.seek(self.player.position() + Duration::from_secs(5)),
            KeyCode::Left => self.player.seek(self.player.position().saturating_sub(Duration::from_secs(5))),
            _ => {}
        }
    }

    pub fn mouse(&mut self, m: MouseEvent) {
        match m.kind {
            MouseEventKind::Moved => self.hovered = self.row_at(m.column, m.row),
            MouseEventKind::ScrollDown => self.scroll(3),
            MouseEventKind::ScrollUp => self.scroll(-3),
            MouseEventKind::Down(MouseButton::Left) => {
                if self.in_timeline(m.column, m.row) {
                    self.dragging = true;
                    self.seek_to_x(m.column);
                } else if let Some(vi) = self.row_at(m.column, m.row) {
                    self.play_view(vi);
                }
            }
            MouseEventKind::Drag(MouseButton::Left) => {
                if self.dragging {
                    self.seek_to_x(m.column);
                }
            }
            MouseEventKind::Up(MouseButton::Left) => self.dragging = false,
            _ => {}
        }
    }
}

/// The track indices whose name contains `query` (case-insensitive); the whole library when empty.
fn matching(tracks: &[Track], query: &str) -> Vec<usize> {
    if query.is_empty() {
        return (0..tracks.len()).collect();
    }
    let q = query.to_lowercase();
    tracks
        .iter()
        .enumerate()
        .filter(|(_, t)| t.name.to_lowercase().contains(&q))
        .map(|(i, _)| i)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    fn track(name: &str) -> Track {
        Track { path: PathBuf::from(name), name: name.to_string() }
    }

    #[test]
    fn search_filters_case_insensitively() {
        let tracks = vec![track("Blinding Lights"), track("blind faith"), track("Sunset"), track("SUNNY day")];
        assert_eq!(matching(&tracks, ""), vec![0, 1, 2, 3]);
        assert_eq!(matching(&tracks, "blind"), vec![0, 1]);
        assert_eq!(matching(&tracks, "SUN"), vec![2, 3]);
        assert_eq!(matching(&tracks, "light"), vec![0]);
        assert!(matching(&tracks, "zzz").is_empty());
    }
}
