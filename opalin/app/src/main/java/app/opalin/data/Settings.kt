package app.opalin.data

import android.content.Context
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.core.stringSetPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import app.opalin.core.extra.FilterSettings
import app.opalin.core.extra.SponsorBlock
import app.opalin.core.stream.QualityRule
import app.opalin.ui.Tab
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

enum class ThemeMode { SYSTEM, LIGHT, DARK, AMOLED }
enum class SkipMode { AUTO, BUTTON, OFF }

data class AppSettings(
    val theme: ThemeMode = ThemeMode.AMOLED,
    val quality: QualityRule = QualityRule(),
    val av1: Boolean = true,
    val filters: FilterSettings = FilterSettings(),
    val sponsorCategories: Set<String> = setOf("sponsor", "selfpromo", "interaction"),
    val skipMode: SkipMode = SkipMode.AUTO,
    val dislikes: Boolean = true,
    val launchTab: Tab = Tab.HOME,
    val autoplay: Boolean = true,
    val dubLanguage: String? = null,
    val showShortsTab: Boolean = true,
    val captionsByDefault: Boolean = false,
    val source: String = "Auto",
    val backgroundPlay: Boolean = true,
)

private val Context.store by preferencesDataStore("settings")

class SettingsRepo(private val context: Context) {
    private object K {
        val theme = stringPreferencesKey("theme")
        val wifi = intPreferencesKey("wifiMax")
        val cell = intPreferencesKey("cellMax")
        val hdr = booleanPreferencesKey("hdr")
        val av1 = booleanPreferencesKey("av1")
        val hideShorts = booleanPreferencesKey("hideShorts")
        val blocked = stringSetPreferencesKey("blocked")
        val keywords = stringSetPreferencesKey("keywords")
        val sbCats = stringSetPreferencesKey("sbCats")
        val skip = stringPreferencesKey("skip")
        val dislikes = booleanPreferencesKey("dislikes")
        val launch = stringPreferencesKey("launch")
        val autoplay = booleanPreferencesKey("autoplay")
        val dub = stringPreferencesKey("dub")
        val shortsTab = booleanPreferencesKey("shortsTab")
        val captions = booleanPreferencesKey("captions")
        val source = stringPreferencesKey("source")
        val background = booleanPreferencesKey("background")
    }

    val flow: Flow<AppSettings> = context.store.data.map { it.toSettings() }

    private fun Preferences.toSettings(): AppSettings {
        val d = AppSettings()
        return AppSettings(
            theme = this[K.theme]?.let { runCatching { ThemeMode.valueOf(it) }.getOrNull() } ?: d.theme,
            quality = QualityRule(this[K.wifi] ?: d.quality.wifiMax, this[K.cell] ?: d.quality.cellMax, this[K.hdr] ?: d.quality.preferHdr),
            av1 = this[K.av1] ?: d.av1,
            filters = FilterSettings(this[K.hideShorts] ?: false, this[K.blocked].orEmpty(), this[K.keywords].orEmpty()),
            sponsorCategories = this[K.sbCats] ?: d.sponsorCategories,
            skipMode = this[K.skip]?.let { runCatching { SkipMode.valueOf(it) }.getOrNull() } ?: d.skipMode,
            dislikes = this[K.dislikes] ?: d.dislikes,
            launchTab = this[K.launch]?.let { runCatching { Tab.valueOf(it) }.getOrNull() } ?: d.launchTab,
            autoplay = this[K.autoplay] ?: d.autoplay,
            dubLanguage = this[K.dub],
            showShortsTab = this[K.shortsTab] ?: d.showShortsTab,
            captionsByDefault = this[K.captions] ?: d.captionsByDefault,
            source = this[K.source] ?: d.source,
            backgroundPlay = this[K.background] ?: d.backgroundPlay,
        )
    }

    suspend fun update(f: (AppSettings) -> AppSettings) {
        context.store.edit { p ->
            val s = f(p.toSettings())
            p[K.theme] = s.theme.name
            p[K.wifi] = s.quality.wifiMax
            p[K.cell] = s.quality.cellMax
            p[K.hdr] = s.quality.preferHdr
            p[K.av1] = s.av1
            p[K.hideShorts] = s.filters.hideShorts
            p[K.blocked] = s.filters.blockedChannels
            p[K.keywords] = s.filters.keywords
            p[K.sbCats] = s.sponsorCategories.filter { it in SponsorBlock.CATEGORIES }.toSet()
            p[K.skip] = s.skipMode.name
            p[K.dislikes] = s.dislikes
            p[K.launch] = s.launchTab.name
            p[K.autoplay] = s.autoplay
            if (s.dubLanguage == null) p.remove(K.dub) else p[K.dub] = s.dubLanguage
            p[K.shortsTab] = s.showShortsTab
            p[K.captions] = s.captionsByDefault
            p[K.source] = s.source
            p[K.background] = s.backgroundPlay
        }
    }
}
