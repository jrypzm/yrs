package app.opalin.ui.components

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.layout.LazyLayoutCacheWindow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.opalin.core.model.Chip
import app.opalin.core.model.VideoItem
import app.opalin.ui.feed.PagedFeed
import coil3.compose.AsyncImage

@Composable
fun TopBar(title: String?, onBack: (() -> Unit)? = null, actions: @Composable () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().height(56.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (onBack != null) IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back") }
        else Spacer(Modifier.width(12.dp))
        Text(title.orEmpty(), style = MaterialTheme.typography.titleLarge, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        actions()
    }
}

/**
 * Feeds build the next screenful (and start its thumbnails) before it scrolls into view, and keep the
 * last half screen, so fast flings on a 120 Hz screen don't land on blank cards.
 */
@OptIn(ExperimentalFoundationApi::class)
internal val FeedCacheWindow = LazyLayoutCacheWindow(aheadFraction = 1f, behindFraction = 0.5f)

/** The one list every feed uses: refresh, endless scroll, shelves, chips, empty and error states. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun FeedList(
    feed: PagedFeed,
    onVideo: (VideoItem) -> Unit,
    onLongVideo: (VideoItem) -> Unit,
    empty: @Composable () -> Unit = { Message("Nothing here yet.") },
    selectedChip: String? = null,
    onChip: ((Chip?) -> Unit)? = null,
    header: (LazyListScope.() -> Unit)? = null,
) {
    val state = rememberLazyListState(cacheWindow = FeedCacheWindow)
    val nearEnd by remember {
        derivedStateOf {
            val last = state.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            last >= state.layoutInfo.totalItemsCount - 4
        }
    }
    // Re-checked whenever a load finishes, so a short page that leaves the end in view loads the next one.
    LaunchedEffect(feed) {
        snapshotFlow { nearEnd && feed.loadedOnce && !feed.loading && feed.canLoadMore }.collect { if (it) feed.loadMore() }
    }

    PullToRefreshBox(isRefreshing = feed.refreshing, onRefresh = { feed.refresh() }, modifier = Modifier.fillMaxSize()) {
        LazyColumn(state = state, modifier = Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 24.dp)) {
            header?.invoke(this)
            if (onChip != null && feed.chips.isNotEmpty()) {
                item(key = "chips", contentType = "chips") {
                    LazyRow(contentPadding = PaddingValues(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 12.dp)) {
                        items(feed.chips, key = { it.token }) { c ->
                            FilterChip(
                                selected = selectedChip == c.token,
                                onClick = { onChip(if (selectedChip == c.token) null else c) },
                                label = { Text(c.title) },
                                colors = FilterChipDefaults.filterChipColors(),
                            )
                        }
                    }
                }
            }
            feed.shelves.forEachIndexed { si, shelf ->
                val shorts = shelf.items.all { it.isShort }
                if (shelf.title != null) {
                    item(key = "h$si${shelf.title}", contentType = "header") {
                        Text(shelf.title!!, style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 12.dp))
                    }
                }
                if (shorts) {
                    item(key = "shorts$si", contentType = "shorts") { ShortsRow(shelf.items, onVideo) }
                } else {
                    items(shelf.items, key = { "$si-${it.id}" }, contentType = { "video" }) { v -> VideoCard(v, onClick = { onVideo(v) }, onLongClick = { onLongVideo(v) }) }
                }
            }
            when {
                feed.error != null -> item(key = "err") {
                    Column(Modifier.fillMaxWidth().padding(32.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(feed.error!!, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
                        Spacer(Modifier.height(12.dp))
                        OutlinedButton(onClick = { feed.retry() }) { Text("Try again") }
                    }
                }
                feed.loading && !feed.refreshing -> item(key = "loading") {
                    Box(Modifier.fillMaxWidth().padding(32.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(Modifier.size(28.dp), strokeWidth = 2.5.dp) }
                }
                feed.loadedOnce && feed.items.isEmpty() -> item(key = "empty") { empty() }
            }
        }
    }
}

@Composable
fun ShortsRow(items: List<VideoItem>, onVideo: (VideoItem) -> Unit) {
    LazyRow(contentPadding = PaddingValues(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 20.dp)) {
        items(items, key = { it.id }) { v ->
            Column(Modifier.width(132.dp).clickable { onVideo(v) }) {
                Thumbnail(
                    v, size = Thumbs.Size.SMALL,
                    modifier = Modifier.fillMaxWidth().aspectRatio(9f / 16f).clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surfaceVariant),
                )
                Text(v.title, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp))
            }
        }
    }
}

@Composable
fun Message(text: String, action: String? = null, onAction: () -> Unit = {}) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 48.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(text, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
        if (action != null) {
            Spacer(Modifier.height(16.dp))
            Button(onClick = onAction) { Text(action) }
        }
    }
}

@Composable
fun Avatar(url: String?, size: Int = 32, modifier: Modifier = Modifier) {
    AsyncImage(
        model = url, contentDescription = null, contentScale = ContentScale.Crop,
        modifier = modifier.size(size.dp).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant),
    )
}
