// Migrated from the profile user.js (system level via AutoConfig).
// Animations, scroll, background work, fullscreen under i3,
// translations, homepage, and the flat compact UI density.
// toolkit.legacyUserProfileCustomizations.stylesheets is dropped:
// chrome CSS is now injected by system-level JS, not userChrome.css.

// Animations, scroll, background work
pref("general.smoothScroll", false);
pref("general.smoothScroll.mouseWheel", false);
pref("toolkit.cosmeticAnimations.enabled", false);
pref("browser.fullscreen.animate", false);
pref("network.prefetch-next", false);
pref("network.dns.disablePrefetch", true);
pref("network.predictor.enabled", false);
pref("browser.urlbar.speculativeConnect.enabled", false);
pref("browser.tabs.unloadOnLowMemory", true);
pref("browser.tabs.hoverPreview.enabled", false);
pref("browser.tabs.hoverPreview.showThumbnails", false);
pref("media.autoplay.default", 5);

// Fullscreen: keep tabs and toolbars visible in F11 fullscreen
pref("browser.fullscreen.autohide", false);
// Fullscreen API (Alt-Enter): hide browser chrome inside the current tiled window
pref("full-screen-api.ignore-widgets", true);
// Allow the extension to restore fullscreen after an i3 fullscreen toggle
pref("full-screen-api.allow-trusted-requests-only", false);
// The extension shows its own compact top-right status for one second
pref("full-screen-api.warning.timeout", 0);

// Translation: disable popup and the feature
pref("browser.translations.automaticallyPopup", false);
pref("browser.translations.enable", false);

// Extensions: do not auto-disable sideloaded or local-profile extensions
pref("extensions.autoDisableScopes", 0);

// Homepage
pref("browser.startup.page", 1);
pref("browser.startup.homepage", "file:///home/sy/.config/surfingkeys/home.html");

// Allow extensions with <all_urls> (Surfingkeys) to run on local file pages
pref("extensions.webextensions.fileSchemeAccess.requireOptIn", false);

// Flat compact UI
pref("ui.prefersReducedMotion", 1);
pref("browser.uidensity", 1);
pref("layout.css.backdrop-filter.enabled", false);

// Never show the bookmarks toolbar
pref("browser.toolbars.bookmarks.visibility", "never");

// New tab: keep keyboard focus in the page, not the hidden urlbar
pref("browser.newtabpage.activity-stream.improvesearch.handoffToAwesomebar", false);

// --- Intentional prefs found only in prefs.js (non-default values) ---

// Theme: compact dark, content/toolbar following the theme value 0
pref("extensions.activeThemeID", "firefox-compact-dark@mozilla.org");
pref("browser.theme.content-theme", 0);
pref("browser.theme.toolbar-theme", 0);

// Allow unsigned/local extensions (matches autoDisableScopes above)
pref("xpinstall.signatures.required", false);

// Typeahead find: no flashing bar
pref("accessibility.typeaheadfind.flashBar", 0);

// No speculative parallel connections (matches prefetch disables above)
pref("network.http.speculative-parallel-limit", 0);

// Do not show the about:config warning again
pref("browser.aboutConfig.showWarning", false);
