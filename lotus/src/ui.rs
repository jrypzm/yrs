//! Drawing lotus: a quiet list, and a player along the bottom.

use std::time::Duration;

use ratatui::layout::{Alignment, Constraint, Layout, Rect};
use ratatui::style::{Color, Modifier, Style};
use ratatui::text::{Line, Span};
use ratatui::widgets::{Block, Paragraph};
use ratatui::Frame;

use crate::app::App;

const ACCENT: Color = Color::Rgb(0xE8, 0x7B, 0xA8); // a lotus rose
const TEXT: Color = Color::Rgb(0xDA, 0xDA, 0xDE);
const SOFT: Color = Color::Rgb(0xA6, 0xA6, 0xAD);
const DIM: Color = Color::Rgb(0x6C, 0x6C, 0x74);
const FAINT: Color = Color::Rgb(0x39, 0x39, 0x40);
const HOVER_BG: Color = Color::Rgb(0x2B, 0x20, 0x26);
const PLAY_BG: Color = Color::Rgb(0x24, 0x19, 0x1F);
const SEL_BG: Color = Color::Rgb(0x1B, 0x17, 0x19);

pub fn render(f: &mut Frame, app: &mut App) {
    let area = f.area();
    let rows = Layout::vertical([Constraint::Min(1), Constraint::Length(4)]).split(area);
    render_list(f, app, rows[0]);
    render_bar(f, app, rows[1]);
}

fn render_list(f: &mut Frame, app: &mut App, area: Rect) {
    let inner = Rect {
        x: area.x + 2,
        y: area.y + 1,
        width: area.width.saturating_sub(4),
        height: area.height.saturating_sub(1),
    };
    app.list = inner;
    app.rows = inner.height as usize;

    // keep the selection in view and the offset sane after any resize
    if app.selected < app.offset {
        app.offset = app.selected;
    } else if app.rows > 0 && app.selected >= app.offset + app.rows {
        app.offset = app.selected + 1 - app.rows;
    }
    let max_off = app.tracks.len().saturating_sub(app.rows);
    if app.offset > max_off {
        app.offset = max_off;
    }

    if app.tracks.is_empty() {
        let msg = Paragraph::new(Line::from(vec![
            Span::styled("No music here.  ", Style::new().fg(TEXT)),
            Span::styled("Put songs in ~/Music, or run  lotus <folder>", Style::new().fg(DIM)),
        ]));
        f.render_widget(msg, inner);
        return;
    }

    let end = (app.offset + app.rows).min(app.tracks.len());
    for (row, idx) in (app.offset..end).enumerate() {
        let y = inner.y + row as u16;
        let line = Rect { x: inner.x, y, width: inner.width, height: 1 };
        let playing = app.player.current == Some(idx);
        let hovered = app.hovered == Some(idx);
        let selected = app.hovered.is_none() && app.selected == idx;

        let bg = if hovered {
            HOVER_BG
        } else if playing {
            PLAY_BG
        } else if selected {
            SEL_BG
        } else {
            Color::Reset
        };
        if bg != Color::Reset {
            f.render_widget(Block::new().style(Style::new().bg(bg)), line);
        }

        let (marker, fg, modifier) = if playing {
            ("▶  ", ACCENT, Modifier::BOLD)
        } else if hovered || selected {
            ("   ", TEXT, Modifier::empty())
        } else {
            ("   ", SOFT, Modifier::empty())
        };

        let text = format!("{marker}{}", app.tracks[idx].name);
        let p = Paragraph::new(Line::from(Span::styled(text, Style::new().fg(fg).add_modifier(modifier))));
        f.render_widget(
            p,
            Rect { x: inner.x + 1, y, width: inner.width.saturating_sub(2), height: 1 },
        );
    }
}

fn render_bar(f: &mut Frame, app: &mut App, area: Rect) {
    let pad_x = area.x + 2;
    let width = area.width.saturating_sub(4);

    // a hairline between the list and the player
    f.render_widget(
        Paragraph::new(Span::styled("─".repeat(width as usize), Style::new().fg(FAINT))),
        Rect { x: pad_x, y: area.y, width, height: 1 },
    );

    // the song, with a play/pause mark
    let (icon, icon_fg) = match app.player.current {
        Some(_) if app.player.paused => ("⏸", DIM),
        Some(_) => ("▶", ACCENT),
        None => ("♪", FAINT),
    };
    let (label, label_fg) = match app.player.current {
        Some(_) => (app.player.label.clone(), TEXT),
        None => ("Nothing playing".to_string(), DIM),
    };
    let label_line = Line::from(vec![
        Span::styled(format!("{icon}  "), Style::new().fg(icon_fg).add_modifier(Modifier::BOLD)),
        Span::styled(label, Style::new().fg(label_fg).add_modifier(Modifier::BOLD)),
    ]);
    f.render_widget(Paragraph::new(label_line), Rect { x: pad_x, y: area.y + 1, width, height: 1 });

    // the timeline: elapsed  ━━━●────  total
    let tl_y = area.y + 2;
    let pos = app.player.position();
    let dur = app.player.duration;
    let tw = 5u16;

    let left = Rect { x: pad_x, y: tl_y, width: tw.min(width), height: 1 };
    let bar = Rect {
        x: pad_x + tw + 2,
        y: tl_y,
        width: width.saturating_sub(2 * (tw + 2)),
        height: 1,
    };
    let right = Rect { x: pad_x + width.saturating_sub(tw), y: tl_y, width: tw, height: 1 };
    app.timeline = bar;

    f.render_widget(
        Paragraph::new(Span::styled(fmt_time(pos), Style::new().fg(DIM))),
        left,
    );
    let total = if dur > Duration::ZERO { fmt_time(dur) } else { "--:--".to_string() };
    f.render_widget(
        Paragraph::new(Span::styled(total, Style::new().fg(DIM))).alignment(Alignment::Right),
        right,
    );

    // the draggable line itself
    let w = bar.width as usize;
    if w > 0 {
        let frac = if dur > Duration::ZERO {
            (pos.as_secs_f64() / dur.as_secs_f64()).clamp(0.0, 1.0)
        } else {
            0.0
        };
        let knob = ((frac * (w.saturating_sub(1)) as f64).round() as usize).min(w - 1);
        let mut spans = Vec::new();
        if knob > 0 {
            spans.push(Span::styled("━".repeat(knob), Style::new().fg(ACCENT)));
        }
        spans.push(Span::styled("●", Style::new().fg(ACCENT).add_modifier(Modifier::BOLD)));
        let rest = w.saturating_sub(knob + 1);
        if rest > 0 {
            spans.push(Span::styled("─".repeat(rest), Style::new().fg(FAINT)));
        }
        f.render_widget(Paragraph::new(Line::from(spans)), bar);
    }
}

fn fmt_time(d: Duration) -> String {
    let s = d.as_secs();
    format!("{}:{:02}", s / 60, s % 60)
}
