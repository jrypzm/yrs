//! Playback: one song at a time, with position and seeking, over rodio.

use std::error::Error;
use std::path::Path;
use std::time::Duration;

use rodio::{OutputStream, OutputStreamHandle, Sink};

use crate::decode;

pub struct Player {
    // the stream must stay alive for sound to play; we never touch it again
    _stream: OutputStream,
    handle: OutputStreamHandle,
    sink: Sink,
    pub current: Option<usize>,
    pub paused: bool,
    pub duration: Duration,
    pub label: String,
}

impl Player {
    pub fn new() -> Result<Self, Box<dyn Error>> {
        let (stream, handle) = OutputStream::try_default()?;
        let sink = Sink::try_new(&handle)?;
        Ok(Self {
            _stream: stream,
            handle,
            sink,
            current: None,
            paused: false,
            duration: Duration::ZERO,
            label: String::new(),
        })
    }

    pub fn play(&mut self, index: usize, path: &Path, label: String, duration: Duration) -> Result<(), Box<dyn Error>> {
        // decode first — this never panics; a broken file just returns an error — then swap in a
        // fresh sink, so a file that can't play never disturbs the one already playing
        let song = decode::open(path).map_err(std::io::Error::other)?;
        self.sink.stop();
        self.sink = Sink::try_new(&self.handle)?;
        self.sink.append(song);
        self.sink.play();
        self.current = Some(index);
        self.paused = false;
        self.duration = duration;
        self.label = label;
        Ok(())
    }

    pub fn toggle(&mut self) {
        if self.current.is_none() {
            return;
        }
        if self.sink.is_paused() {
            self.sink.play();
            self.paused = false;
        } else {
            self.sink.pause();
            self.paused = true;
        }
    }

    /// A song is actually sounding (not stopped, not paused) — so the timeline is moving.
    pub fn playing(&self) -> bool {
        self.current.is_some() && !self.paused
    }

    pub fn position(&self) -> Duration {
        let p = self.sink.get_pos();
        if self.duration > Duration::ZERO && p > self.duration {
            self.duration
        } else {
            p
        }
    }

    pub fn seek(&mut self, to: Duration) {
        let to = if self.duration > Duration::ZERO && to > self.duration {
            self.duration
        } else {
            to
        };
        let _ = self.sink.try_seek(to);
    }

    /// The song reached its end and the next one should take over.
    pub fn finished(&self) -> bool {
        self.current.is_some() && !self.paused && self.sink.empty()
    }
}
