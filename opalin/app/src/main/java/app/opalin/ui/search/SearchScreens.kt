package app.opalin.ui.search

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.outlined.History
import androidx.compose.material.icons.outlined.NorthWest
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import app.opalin.container
import app.opalin.core.api.SearchFilter
import app.opalin.data.SearchHistory
import app.opalin.ui.LocalNav
import app.opalin.ui.Screen
import app.opalin.ui.feed.FeedScreen
import kotlinx.coroutines.delay

@Composable
fun SearchScreen() {
    val ctx = LocalContext.current
    val c = ctx.container
    val nav = LocalNav.current
    var query by remember { mutableStateOf("") }
    var suggestions by remember { mutableStateOf<List<String>>(emptyList()) }
    var history by remember { mutableStateOf(SearchHistory.load(ctx)) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    LaunchedEffect(query) {
        if (query.isBlank()) { suggestions = emptyList(); return@LaunchedEffect }
        delay(150)
        suggestions = runCatching { c.youTube.suggestions(query) }.getOrDefault(emptyList())
    }
    fun submit(q: String) {
        if (q.isBlank()) return
        SearchHistory.record(ctx, q)
        nav.pop()
        nav.push(Screen.SearchResults(q.trim()))
    }

    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(end = 12.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { nav.pop() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back") }
            TextField(
                value = query, onValueChange = { query = it },
                placeholder = { Text("Search YouTube") },
                singleLine = true,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { submit(query) }),
                shape = MaterialTheme.shapes.extraLarge,
                colors = TextFieldDefaults.colors(focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent),
                modifier = Modifier.weight(1f).focusRequester(focus),
            )
        }
        LazyColumn(Modifier.fillMaxSize()) {
            val rows = if (query.isBlank()) history.map { it to true } else suggestions.map { it to false }
            items(rows, key = { it.first + it.second }) { (text, past) ->
                Row(Modifier.fillMaxWidth().clickable { submit(text) }.padding(horizontal = 20.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(if (past) Icons.Outlined.History else Icons.Outlined.Search, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.width(18.dp))
                    Text(text, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                    IconButton(onClick = { query = "$text " }) { Icon(Icons.Outlined.NorthWest, contentDescription = "Edit search", tint = MaterialTheme.colorScheme.onSurfaceVariant) }
                }
            }
            if (query.isBlank() && history.isNotEmpty()) item {
                TextButton(onClick = { SearchHistory.clear(ctx); history = emptyList() }, modifier = Modifier.padding(horizontal = 8.dp)) { Text("Clear search history") }
            }
        }
    }
}

@Composable
fun SearchResultsScreen(query: String) {
    val c = LocalContext.current.container
    val nav = LocalNav.current
    var filter by remember(query) { mutableStateOf(SearchFilter.ALL) }
    Column(Modifier.fillMaxSize()) {
        LazyRow(contentPadding = PaddingValues(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            item { IconButton(onClick = { nav.pop() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back") } }
            items(listOf(SearchFilter.ALL, SearchFilter.VIDEOS, SearchFilter.SHORTS, SearchFilter.LIVE)) { f ->
                FilterChip(selected = filter == f, onClick = { filter = f }, label = { Text(f.name.lowercase().replaceFirstChar { it.uppercase() }) }, modifier = Modifier.padding(top = 8.dp))
            }
        }
        FeedScreen(title = query, key = query + filter, showBack = false) { t, _ -> c.youTube.search(query, filter, t) }
    }
}
