//! Finding the music: every audio file under a folder, newest-modified first, folders never listed.

use std::path::{Path, PathBuf};
use std::time::Duration;
use walkdir::WalkDir;

#[derive(Clone)]
pub struct Track {
    pub path: PathBuf,
    /// What the list shows — the file's name without its extension.
    pub name: String,
}

const EXTS: &[&str] = &[
    "mp3", "flac", "wav", "ogg", "oga", "opus", "m4a", "aac", "mp4", "alac", "aiff", "aif", "wma",
];

fn is_audio(path: &Path) -> bool {
    path.extension()
        .and_then(|e| e.to_str())
        .map(|e| EXTS.contains(&e.to_ascii_lowercase().as_str()))
        .unwrap_or(false)
}

/// Every audio file under `root`, reading into subfolders, as a flat list — folders are never shown.
/// Sorted so the most recently modified file is first.
pub fn scan(root: &Path) -> Vec<Track> {
    let mut found: Vec<(PathBuf, std::time::SystemTime)> = WalkDir::new(root)
        .follow_links(true)
        .into_iter()
        .filter_map(|e| e.ok())
        .filter(|e| e.file_type().is_file() && is_audio(e.path()))
        .filter_map(|e| {
            let modified = e.metadata().ok()?.modified().ok()?;
            Some((e.path().to_path_buf(), modified))
        })
        .collect();

    // newest-modified first
    found.sort_by(|a, b| b.1.cmp(&a.1));

    found
        .into_iter()
        .map(|(path, _)| {
            let name = path
                .file_stem()
                .and_then(|s| s.to_str())
                .unwrap_or("Unknown")
                .to_string();
            Track { path, name }
        })
        .collect()
}

/// The label and length to show in the player bar, read from the file's tags only when it starts.
/// Reading is kept off the startup path so opening is instant even with a large library.
pub fn details(path: &Path) -> (String, Duration) {
    use lofty::file::{AudioFile, TaggedFileExt};
    use lofty::tag::Accessor;

    let stem = path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("Unknown")
        .to_string();
    let mut title = stem.clone();
    let mut artist = String::new();
    let mut duration = Duration::ZERO;

    if let Ok(tagged) = lofty::read_from_path(path) {
        duration = tagged.properties().duration();
        if let Some(tag) = tagged.primary_tag().or_else(|| tagged.first_tag()) {
            if let Some(t) = tag.title() {
                if !t.trim().is_empty() {
                    title = t.to_string();
                }
            }
            if let Some(a) = tag.artist() {
                artist = a.to_string();
            }
        }
    }

    let label = if artist.trim().is_empty() {
        title
    } else {
        format!("{title}   ·   {artist}")
    };
    (label, duration)
}
