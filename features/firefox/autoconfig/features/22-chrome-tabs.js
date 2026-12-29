// Migrated from profile userChrome.css (system level via AutoConfig).
// Dark grey tab strip, minimal tab bar height, dividers.
// Injected into every chrome:// document; selectors only match browser.xhtml.
// Data only: the loader (autoconfig sandbox) registers the observer
// and injects this CSS. Observers registered from feature sandboxes
// do not fire in the GUI browser window.
(function () {
  if (typeof OCFeatures !== "undefined") {
    OCFeatures.tabsCss = `
/* Dark grey tab strip; only the selected tab is highlighted */
#TabsToolbar {
    background-color: #1b1b1d !important;
}

#TabsToolbar .tab-label {
    color: #a8a8a8 !important;
}

#TabsToolbar .tabbrowser-tab[selected] .tab-content,
#TabsToolbar .tabbrowser-tab[visuallyselected] .tab-content,
#TabsToolbar tab[selected] .tab-content,
#TabsToolbar tab[visuallyselected] .tab-content,
#TabsToolbar .tab-content[selected] {
    background-color: #35353b !important;
}

#TabsToolbar .tabbrowser-tab[selected] .tab-label,
#TabsToolbar .tabbrowser-tab[visuallyselected] .tab-label,
#TabsToolbar tab[selected] .tab-label,
#TabsToolbar tab[visuallyselected] .tab-label {
    color: #f5ebd6 !important;
}

/* Divider between inactive tabs */
#TabsToolbar .tabbrowser-tab:not([selected]):not([visuallyselected]) + .tabbrowser-tab:not([selected]):not([visuallyselected]) {
    border-inline-start: 1px solid #3a3a40 !important;
}

/* Tab title padding */
#TabsToolbar .tab-content {
    padding-inline: 14px !important;
    padding-block: 6px !important;
}

/* Minimal tab bar height */
:root {
    --tab-min-height: 22px !important;
    --tab-margin-block: 0px !important;
    --tabstrip-min-height: 22px !important;
}

#TabsToolbar,
#TabsToolbar-customization-target,
#tabbrowser-tabs {
    min-height: 0 !important;
    padding-block: 0 !important;
}

#TabsToolbar .tab-content {
    padding-block: 2px !important;
}

/* Separator on the right edge of the last tab */
#TabsToolbar .tabbrowser-tab:last-child {
    border-inline-end: 1px solid #3a3a40 !important;
}
`;
  }
})();
