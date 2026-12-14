package app.opalin.core.model

data class VideoItem(
    val id: String,
    val title: String,
    val channel: String = "",
    val channelId: String? = null,
    val thumb: String = "https://i.ytimg.com/vi/$id/hqdefault.jpg",
    val durationText: String? = null,
    val viewsText: String? = null,
    val publishedText: String? = null,
    val isShort: Boolean = false,
    val isLive: Boolean = false,
    val progress: Float? = null,
)

data class Shelf(val title: String?, val items: List<VideoItem>, val more: String? = null)

data class Chip(val title: String, val token: String)

data class FeedPage(val shelves: List<Shelf>, val chips: List<Chip> = emptyList(), val next: String? = null) {
    val items: List<VideoItem> get() = shelves.flatMap { it.items }

    companion object {
        val EMPTY = FeedPage(emptyList())
    }
}
