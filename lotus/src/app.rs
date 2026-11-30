//! What's on screen and what the keyboard and mouse do to it.

use std::time::Duration;

use ratatui::crossterm::event::{KeyCode, KeyEvent, KeyModifiers, MouseButton, MouseEvent, MouseEventKind};
use ratatui::layout::Rect;

use crate::library::{self, Track};
use crate::player::Player;

pub struct App {
    pub tracks: Vec<Track>,
    pub player: Player,
    pub selected: usize,
    pub hovered: Option<usize>,
    pub offset: usize,
    pub running: bool,
    pub dragging: bool,

    // captured by the renderer each frame so the mouse can hit-test against it
    pub list: Rect,
    pub rows: usize,
    pub timeline: Rect,
}

impl App {
    pub fn new(tracks: Vec<Track>, player: Player) -> Self {
        Self {
            tracks,
            player,
            selected: 0,
            hovered: None,
            offset: 0,
            running: true,
            dragging: false,
            list: Rect::default(),
            rows: 0,
            timeline: Rect::default(),
        }
    }

    pub fn play(&mut self, index: usize) {
        let Some(track) = self.tracks.get(index) else { return };
        let path = track.path.clone();
        let (label, duration) = library::details(&path);
        if self.player.play(index, &path, label, duration).is_err() {
            // an unreadable file — step over it rather than stalling
            if index + 1 < self.tracks.len() {
                self.play(index + 1);
            }
            return;
        }
        self.selected = index;
        self.ensure_visible();
    }

    pub fn next(&mut self) {
        match self.player.current {
            Some(c) if c + 1 < self.tracks.len() => self.play(c + 1),
            Some(_) => {}
            None if !self.tracks.is_empty() => self.play(self.selected),
            None => {}
        }
    }

    pub fn prev(&mut self) {
        if let Some(c) = self.player.current {
            self.play(c.saturating_sub(1));
        }
    }

    /// Called every loop: hand over to the next song when one ends.
    pub fn tick(&mut self) {
        if self.player.finished() {
            match self.player.current {
                Some(c) if c + 1 < self.tracks.len() => self.play(c + 1),
                _ => self.player.current = None,
            }
        }
    }

    fn move_sel(&mut self, delta: isize) {
        if self.tracks.is_empty() {
            return;
        }
        let last = self.tracks.len() as isize - 1;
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
        let max = self.tracks.len().saturating_sub(self.rows) as isize;
        self.offset = (self.offset as isize + delta).clamp(0, max.max(0)) as usize;
    }

    fn row_at(&self, x: u16, y: u16) -> Option<usize> {
        let a = self.list;
        if a.width == 0 || a.height == 0 {
            return None;
        }
        if x < a.x || x >= a.x + a.width || y < a.y || y >= a.y + a.height {
            return None;
        }
        let idx = self.offset + (y - a.y) as usize;
        (idx < self.tracks.len()).then_some(idx)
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

    pub fn key(&mut self, k: KeyEvent) {
        match k.code {
            KeyCode::Char('q') | KeyCode::Esc => self.running = false,
            KeyCode::Char('c') if k.modifiers.contains(KeyModifiers::CONTROL) => self.running = false,
            KeyCode::Char(' ') => self.player.toggle(),
            KeyCode::Enter => {
                let s = self.selected;
                self.play(s);
            }
            KeyCode::Down | KeyCode::Char('j') => self.move_sel(1),
            KeyCode::Up | KeyCode::Char('k') => self.move_sel(-1),
            KeyCode::PageDown => self.move_sel(self.rows.max(1) as isize),
            KeyCode::PageUp => self.move_sel(-(self.rows.max(1) as isize)),
            KeyCode::Home | KeyCode::Char('g') => {
                self.selected = 0;
                self.ensure_visible();
            }
            KeyCode::End | KeyCode::Char('G') => {
                self.selected = self.tracks.len().saturating_sub(1);
                self.ensure_visible();
            }
            KeyCode::Right => self.player.seek(self.player.position() + Duration::from_secs(5)),
            KeyCode::Left => self.player.seek(self.player.position().saturating_sub(Duration::from_secs(5))),
            KeyCode::Char('n') => self.next(),
            KeyCode::Char('p') => self.prev(),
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
                } else if let Some(idx) = self.row_at(m.column, m.row) {
                    self.selected = idx;
                    self.play(idx);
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
