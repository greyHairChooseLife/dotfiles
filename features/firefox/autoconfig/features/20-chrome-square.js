// Migrated from profile userChrome.css (system level via AutoConfig).
// Square corners everywhere and no UI animations/transitions.
// Injected into every chrome:// document.
// Data only: the loader (autoconfig sandbox) registers the observer
// and injects this CSS. Observers registered from feature sandboxes
// do not fire in the GUI browser window.
(function () {
  if (typeof OCFeatures !== "undefined") {
    OCFeatures.squareCss = `
/* Square corners */
:root {
    --border-radius-xsmall: 0px !important;
    --border-radius-small: 0px !important;
    --border-radius-medium: 0px !important;
    --border-radius-large: 0px !important;
    --border-radius-xlarge: 0px !important;
    --tab-border-radius: 0px !important;
    --button-border-radius: 0px !important;
    --toolbarbutton-border-radius: 0px !important;
    --urlbar-icon-border-radius: 0px !important;
    --arrowpanel-border-radius: 0px !important;
    --panel-border-radius: 0px !important;
    --panel-menuitem-border-radius: 0px !important;
    --menuitem-border-radius: 0px !important;
    --popup-border-radius: 0px !important;
    --input-text-border-radius: 0px !important;
    --card-border-radius: 0px !important;
    --card-cover-image-border-radius: 0px !important;
    --chrome-block-radius: 0px !important;
    --toolbox-background-gradient: none !important;
    --toolbox-background-image: none !important;
    --tab-border-color-accent: none !important;
}

.tab-background,
.tab-stack,
.tab-content,
.tabbrowser-tab,
#urlbar,
#urlbar-background,
#searchbar,
.urlbar-input-container,
#navigator-toolbox,
#TabsToolbar,
#nav-bar,
#PersonalToolbar,
.toolbarbutton-1,
.toolbarbutton-icon,
.toolbarbutton-badge-stack,
menupopup,
panel,
.panel-viewstack,
.panel-subview-body,
menuitem,
menu,
#tabbrowser-tabpanels,
#tabbrowser-tabpanels .browserContainer {
    border-radius: 0px !important;
    background-image: none !important;
    box-shadow: none !important;
    backdrop-filter: none !important;
}

/* No UI animations or transitions */
*, *::before, *::after {
    animation: none !important;
    transition: none !important;
}
`;
  }
})();
