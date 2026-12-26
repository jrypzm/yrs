package com.dn0ne.player.app.domain.playback

// yrs. music: saved by position, so the two retired shuffle modes keep their places.
enum class PlaybackMode {
    Repeat,
    RepeatOne,
    RetiredShuffle,
    Off,
    RetiredShuffleOnce;

    /** Off, then everything, then this song. */
    val next: PlaybackMode
        get() = when (this) {
            Off, RetiredShuffleOnce -> Repeat
            Repeat, RetiredShuffle -> RepeatOne
            RepeatOne -> Off
        }

    companion object {
        /** A phone that last used shuffle wakes up with the same repeat, in order. */
        fun saved(position: Int): PlaybackMode = when (val mode = entries.getOrNull(position) ?: Repeat) {
            RetiredShuffle -> Repeat
            RetiredShuffleOnce -> Off
            else -> mode
        }
    }
}
