// Migrated from profile userChrome.css (system level via AutoConfig).
// Hidden address bar, menu bar, tab toolbar buttons, bookmarks toolbar.
// Injected into every chrome:// document; selectors only match browser.xhtml.
// Data only: the loader (autoconfig sandbox) registers the observer
// and injects this CSS. Observers registered from feature sandboxes
// do not fire in the GUI browser window.
(function () {
  if (typeof OCFeatures !== "undefined") {
    OCFeatures.hiddenCss = `
/* Hide address bar, menu bar, and tab toolbar buttons */
#nav-bar,
#toolbar-menubar,
#new-tab-button,
#tabs-newtab-button,
#alltabs-button,
#smartwindow-group-tabs-button,
#ai-window-toggle,
#firefox-view-button,
.tab-close-button,
.tab-icon-overlay {
    display: none !important;
}

/* Hide the bookmarks toolbar (e.g. Import bookmarks... on new tabs) */
#PersonalToolbar {
    display: none !important;
}
`;
  }
})();
