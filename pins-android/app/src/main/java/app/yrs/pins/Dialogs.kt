// Dialogs and sheets shared by every screen: confirm, text input, progress with Stop, a bottom-sheet menu
// (the Android form of the iPhone's long-press menus), and the board picker.

package app.yrs.pins

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

class SheetItem(val label: String, val icon: ImageVector? = null, val destructive: Boolean = false, val action: () -> Unit)

sealed class Dlg {
    class Confirm(val title: String, val message: String?, val action: String, val destructive: Boolean = true, val onYes: () -> Unit) : Dlg()
    class Input(val title: String, val message: String? = null, val initial: String = "", val placeholder: String = "Name",
                val buttons: List<Pair<String, (String) -> Unit>>, val cancel: String = "Cancel") : Dlg()
    class Progress(val title: String, message: String = "Preparing…", val onStop: (() -> Unit)? = null) : Dlg() {
        var message by mutableStateOf(message)
        var fraction by mutableStateOf<Float?>(null)
    }
    class Sheet(val title: String?, val items: List<SheetItem>) : Dlg()
    class PickBoard(val title: String, val onPick: (Board) -> Unit) : Dlg()
}

object Dialogs {
    var current by mutableStateOf<Dlg?>(null)
        private set
    fun show(d: Dlg) { current = d }
    fun dismiss(d: Dlg? = null) { if (d == null || current === d) current = null }

    fun progress(title: String, onStop: (() -> Unit)? = null) = Dlg.Progress(title, onStop = onStop).also { show(it) }
    fun confirm(title: String, message: String?, action: String, destructive: Boolean = true, onYes: () -> Unit) = show(Dlg.Confirm(title, message, action, destructive, onYes))
    fun sheet(title: String?, items: List<SheetItem>) = show(Dlg.Sheet(title, items))
    fun pickBoard(title: String, onPick: (Board) -> Unit) = show(Dlg.PickBoard(title, onPick))

    /** "New board" with Create / Create secret; `done` gets the new board (id may be empty if none came back). */
    fun newBoard(done: (Board?) -> Unit) {
        fun create(name: String, secret: Boolean) = appScope.launch {
            try {
                val id = Pinterest.createBoard(name, secret)
                done(Board.local(id ?: "", name.trim(), secret))
            } catch (e: Exception) { Toasts.show(offlineMessage(e)); done(null) }
        }
        show(Dlg.Input("New board", placeholder = "Name", buttons = listOf(
            "Create" to { n -> create(n, false) },
            "Create secret" to { n -> create(n, true) },
        )))
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DialogHost() {
    when (val d = Dialogs.current) {
        null -> {}
        is Dlg.Confirm -> AlertDialog(
            onDismissRequest = { Dialogs.dismiss(d) },
            containerColor = Style.card, shape = RoundedCornerShape(24.dp),
            title = { Text(d.title, color = Color.White, style = T.title3) },
            text = d.message?.let { { Text(it, color = Style.dim, style = T.subhead) } },
            confirmButton = { TextButton(onClick = { Dialogs.dismiss(d); d.onYes() }) { Text(d.action, color = if (d.destructive) Style.accent else Color.White, fontWeight = FontWeight.SemiBold) } },
            dismissButton = { TextButton(onClick = { Dialogs.dismiss(d) }) { Text("Cancel", color = Style.dim) } },
        )
        is Dlg.Input -> {
            var text by remember(d) { mutableStateOf(d.initial) }
            val focus = remember { FocusRequester() }
            LaunchedEffect(d) { focus.requestFocus() }
            AlertDialog(
                onDismissRequest = { Dialogs.dismiss(d) },
                containerColor = Style.card, shape = RoundedCornerShape(24.dp),
                title = { Text(d.title, color = Color.White, style = T.title3) },
                text = {
                    Column {
                        d.message?.let { Text(it, color = Style.dim, modifier = Modifier.padding(bottom = 12.dp)) }
                        OutlinedTextField(text, { text = it }, singleLine = true, placeholder = { Text(d.placeholder) },
                            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words),
                            colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = Color.White, cursorColor = Color.White, focusedTextColor = Color.White, unfocusedTextColor = Color.White),
                            modifier = Modifier.fillMaxWidth().focusRequester(focus))
                    }
                },
                confirmButton = {
                    Row {
                        d.buttons.forEach { (label, act) ->
                            TextButton(onClick = { Dialogs.dismiss(d); act(text) }, enabled = text.isNotBlank()) {
                                Text(label, color = if (text.isNotBlank()) Color.White else Style.dim, fontWeight = FontWeight.SemiBold)
                            }
                        }
                    }
                },
                dismissButton = { TextButton(onClick = { Dialogs.dismiss(d) }) { Text(d.cancel, color = Style.dim) } },
            )
        }
        is Dlg.Progress -> AlertDialog(
            onDismissRequest = {},
            containerColor = Style.card, shape = RoundedCornerShape(24.dp),
            title = { Text(d.title, color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis) },
            text = {
                Column {
                    Text(d.message, color = Style.dim)
                    Spacer(Modifier.size(14.dp))
                    val f = d.fraction
                    if (f != null) LinearProgressIndicator(progress = { f }, color = Style.accent, trackColor = Style.faint, modifier = Modifier.fillMaxWidth())
                    else LinearProgressIndicator(color = Style.accent, trackColor = Style.faint, modifier = Modifier.fillMaxWidth())
                }
            },
            confirmButton = {
                d.onStop?.let { stop -> TextButton(onClick = { Dialogs.dismiss(d); stop() }) { Text("Stop", color = Style.accent, fontWeight = FontWeight.SemiBold) } }
            },
        )
        is Dlg.Sheet -> ModalBottomSheet(onDismissRequest = { Dialogs.dismiss(d) }, containerColor = Style.card,
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
            Column(Modifier.navigationBarsPadding().padding(bottom = 8.dp)) {
                d.title?.takeIf { it.isNotBlank() }?.let {
                    Text(it, color = Style.dim, style = T.footnote, maxLines = 2, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
                }
                d.items.forEach { item ->
                    Row(Modifier.fillMaxWidth().clickable { Dialogs.dismiss(d); item.action() }.padding(horizontal = 24.dp, vertical = 16.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        val c = if (item.destructive) Style.accent else Color.White
                        if (item.icon != null) { Icon(item.icon, null, tint = c, modifier = Modifier.size(22.dp)); Spacer(Modifier.width(18.dp)) }
                        Text(item.label, color = c, style = T.body)
                    }
                }
            }
        }
        is Dlg.PickBoard -> BoardPicker(d)
    }
}

/** Your boards, for choosing where to save or move pins. Row one makes a new board and picks it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun BoardPicker(d: Dlg.PickBoard) {
    var boards by remember { mutableStateOf<List<Board>?>(null) }
    var note by remember { mutableStateOf("Loading…") }
    var serial by remember { mutableStateOf(0) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(serial) {
        try { boards = Pinterest.allBoards(); if (boards!!.isEmpty()) note = "No boards yet." }
        catch (e: Exception) { note = offlineMessage(e); boards = emptyList() }
    }
    ModalBottomSheet(onDismissRequest = { Dialogs.dismiss(d) }, containerColor = Style.card) {
        Text(d.title, color = Color.White, style = T.headline, modifier = Modifier.padding(horizontal = 24.dp, vertical = 6.dp))
        LazyColumn(Modifier.fillMaxWidth().heightIn(max = 560.dp).navigationBarsPadding()) {
            item {
                Row(Modifier.fillMaxWidth().clickable {
                    Dialogs.newBoard { b ->
                        if (b != null && b.id.isNotEmpty()) d.onPick(b)
                        else if (b != null) scope.launch { Dialogs.show(d); serial++ }
                    }
                }.padding(horizontal = 24.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.Add, null, tint = Style.accent); Spacer(Modifier.width(16.dp))
                    Text("New board…", color = Style.accent, style = T.headline)
                }
            }
            val list = boards
            if (list == null || list.isEmpty()) {
                item {
                    Box(Modifier.fillMaxWidth().padding(24.dp)) {
                        if (list == null) CircularProgressIndicator(color = Style.dim, modifier = Modifier.size(24.dp)) else Text(note, color = Style.dim)
                    }
                }
            } else items(list, key = { it.key }) { b ->
                Row(Modifier.fillMaxWidth().clickable { Dialogs.dismiss(d); d.onPick(b) }.padding(horizontal = 24.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    coil3.compose.AsyncImage(model = b.cover, contentDescription = null, contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                        modifier = Modifier.size(48.dp).background(Style.card, RoundedCornerShape(10.dp)).clip16())
                    Column(Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (b.isSecret) { Icon(Icons.Filled.Lock, null, tint = Style.dim, modifier = Modifier.size(14.dp)); Spacer(Modifier.width(4.dp)) }
                            Text(b.name, color = Color.White, style = T.body, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        Text(plural(b.pinCount, "pin"), color = Style.dim, style = T.footnote)
                    }
                }
            }
        }
    }
}
