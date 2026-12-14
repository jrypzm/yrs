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

enum class LikeStatus { LIKE, DISLIKE, NONE }

data class ChannelHeader(
    val id: String?,
    val title: String,
    val handle: String? = null,
    val avatar: String? = null,
    val banner: String? = null,
    val subscribersText: String? = null,
    val description: String? = null,
)

data class ChannelPage(val header: ChannelHeader, val page: FeedPage)

data class PlaylistPage(val title: String, val owner: String?, val countText: String?, val page: FeedPage)

data class Chapter(val startMs: Long, val title: String)

data class WatchInfo(
    val title: String,
    val channel: String,
    val channelId: String?,
    val avatar: String?,
    val subscribersText: String?,
    val viewsText: String?,
    val dateText: String?,
    val likesText: String?,
    val description: String,
    val chapters: List<Chapter>,
    val related: List<VideoItem>,
    val commentsToken: String?,
)

data class AccountState(val subscribed: Boolean = false, val like: LikeStatus = LikeStatus.NONE)

data class Comment(
    val author: String,
    val avatar: String?,
    val text: String,
    val likes: String?,
    val published: String?,
    val replies: String?,
)

data class CommentPage(val items: List<Comment>, val next: String?)
