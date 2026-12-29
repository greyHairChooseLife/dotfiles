//
// Firefox AutoConfig loader + dialog feature.
// Feature data/pref scripts live in ./features/ next to this file in
// the dotfiles checkout and are loaded in filename order. This file
// is installed as a symlink; if the checkout moves, update BASE_URL
// below to the new absolute path.
//
// Observers are registered here, in the AutoConfig sandbox itself.
// Observers registered from feature sandboxes (evalInSandbox) do not
// fire for GUI chrome windows, which broke chrome CSS injection and
// dialog shortcuts when they lived in feature files.
(function () {
  var sandbox = this;
  this.OCFeatures = {};
  var OCFeatures = this.OCFeatures;

  function prefBranch() {
    return Components.classes["@mozilla.org/preferences-service;1"]
      .getService(Components.interfaces.nsIPrefService)
      .QueryInterface(Components.interfaces.nsIPrefBranch);
  }

  // One-time cleanup of temporary diagnostic prefs from earlier rounds.
  try {
    var branch = prefBranch();
    branch.clearUserPref("firefox.ocdebug.log");
    branch.clearUserPref("firefox.ocdebug.loaded");
    branch.clearUserPref("firefox.ocdebug.dialogloaded");
    branch.clearUserPref("firefox.ocdebug.square");
    branch.clearUserPref("firefox.ocdebug.hidden");
    branch.clearUserPref("firefox.ocdebug.tabs");
    branch.clearUserPref("firefox.ocdebug.loadfail");
    branch.clearUserPref("firefox.ocdebug.diag");
  } catch (e) {}


  function observerService() {
    return Components.classes["@mozilla.org/observer-service;1"].getService(
      Components.interfaces.nsIObserverService
    );
  }

  function appendStyle(doc, id, css) {
    if (!css || doc.getElementById(id)) {
      return;
    }
    if (!doc.documentElement) {
      doc.addEventListener(
        "DOMContentLoaded",
        function () {
          appendStyle(doc, id, css);
        },
        { once: true }
      );
      return;
    }
    var style = doc.createElementNS("http://www.w3.org/1999/xhtml", "style");
    style.id = id;
    style.textContent = css;
    doc.documentElement.appendChild(style);
  }

  // ---- Load feature data/pref scripts (10-*, 11-*, 20-*, 21-*, 22-*) ----
  var BASE_URL =
    "file:///home/sy/Systems/dotfiles/features/firefox/autoconfig/features/";
  var FEATURES = [
    "10-prefs-privacy.js",
    "11-prefs-ui.js",
    "20-chrome-square.js",
    "21-chrome-hidden.js",
    "22-chrome-tabs.js",
  ];

  function loadFeature(name) {
    var url = BASE_URL + name;
    try {
      var ds = Components.classes[
        "@mozilla.org/file/directory_service;1"
      ].getService(Components.interfaces.nsIProperties);
      var file = ds.get("Home", Components.interfaces.nsIFile);
      "Systems/dotfiles/features/firefox/autoconfig/features/"
        .split("/")
        .concat([name])
        .forEach(function (part) {
          if (part) {
            file.append(part);
          }
        });
      var fis = Components.classes[
        "@mozilla.org/network/file-input-stream;1"
      ].createInstance(Components.interfaces.nsIFileInputStream);
      fis.init(file, -1, 0, 0);
      var sis = Components.classes[
        "@mozilla.org/scriptableinputstream;1"
      ].createInstance(Components.interfaces.nsIScriptableInputStream);
      sis.init(fis);
      var text = "";
      var avail = 0;
      while ((avail = sis.available()) > 0) {
        text += sis.read(avail);
      }
      fis.close();
      var featureSandbox = Components.utils.Sandbox(
        Services.scriptSecurityManager.getSystemPrincipal(),
        { sandboxPrototype: sandbox, wantXrays: false }
      );
      Components.utils.evalInSandbox(text, featureSandbox, null, url, 1);
    } catch (e) {
    }
  }
  FEATURES.forEach(loadFeature);

  // ---- Chrome CSS injection (all chrome:// documents except dialog) ----
  var chromeObserver = {
    observe: function (subject) {
      try {
        var doc = subject && subject.document;
        if (
          !doc ||
          !doc.location ||
          doc.location.href.indexOf("chrome://") !== 0 ||
          doc.location.href.indexOf("commonDialog.xhtml") >= 0
        ) {
          return;
        }
        appendStyle(doc, "oc-chrome-square", OCFeatures.squareCss);
        appendStyle(doc, "oc-chrome-hidden", OCFeatures.hiddenCss);
        appendStyle(doc, "oc-chrome-tabs", OCFeatures.tabsCss);
      } catch (e) {}
    },
  };
  observerService().addObserver(
    chromeObserver,
    "chrome-document-global-created",
    false
  );

  // ---- Dialog feature: tokens/borders, o/c shortcuts, mnemonic ----
  var MNEMONIC_COLOR = "#c084fc";

  var DIALOG_CSS = `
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
    --button-background-color-primary: var(--button-background-color) !important;
    --button-background-color-primary-hover: var(--button-background-color-hover) !important;
    --button-background-color-primary-active: var(--button-background-color-active) !important;
    --button-background-color-primary-disabled: var(--button-background-color-disabled) !important;
    --button-background-color-primary-selected: var(--button-background-color-selected) !important;
    --button-text-color-primary: var(--button-text-color) !important;
    --button-text-color-primary-hover: var(--button-text-color-hover) !important;
    --button-text-color-primary-active: var(--button-text-color-active) !important;
    --button-text-color-primary-disabled: var(--button-text-color-disabled) !important;
    --button-border-color-primary: var(--button-border-color) !important;
    --button-border-color-primary-hover: var(--button-border-color-hover) !important;
    --button-border-color-primary-active: var(--button-border-color-active) !important;
    --button-border-color-primary-disabled: var(--button-border-color-disabled) !important;
    --button-border: 1px solid var(--button-border-color) !important;
    --button-border-color: #55565e !important;
    --button-border-color-hover: #6e6e77 !important;
    --button-border-color-active: #80808a !important;
    --button-border-color-disabled: #3f3f46 !important;
}
`;

  function labelText(btn) {
    return (
      btn.getAttribute("label") ||
      btn.label ||
      btn.textContent ||
      ""
    ).trim();
  }

  function markMnemonic(btn, letter, force) {
    var label = labelText(btn);
    if (label) {
      if (label.charAt(0).toLowerCase() === letter) {
        btn.setAttribute("data-oc-mnemonic", "1");
      }
      return true;
    }
    if (force) {
      btn.setAttribute("data-oc-mnemonic", "1");
      return true;
    }
    return false;
  }

  function decorate(dialog, force) {
    var acceptBtn = dialog.getButton("accept");
    var cancelBtn = dialog.getButton("cancel");
    if (!acceptBtn || !cancelBtn) {
      return false;
    }
    if (acceptBtn.getAttribute("data-oc-shortcut") !== "1") {
      acceptBtn.setAttribute("accesskey", "o");
      acceptBtn.setAttribute("data-oc-shortcut", "1");
    }
    if (cancelBtn.getAttribute("data-oc-shortcut") !== "1") {
      cancelBtn.setAttribute("accesskey", "c");
      cancelBtn.setAttribute("data-oc-shortcut", "1");
    }
    var root = dialog.shadowRoot;
    if (root && !root.getElementById("oc-mnemonic-style")) {
      var doc = dialog.ownerDocument;
      var style = doc.createElementNS("http://www.w3.org/1999/xhtml", "style");
      style.id = "oc-mnemonic-style";
      style.textContent =
        'button[data-oc-mnemonic="1"] .button-text::first-letter, ' +
        'button[data-oc-mnemonic="1"]::first-letter {' +
        "color: " + MNEMONIC_COLOR + " !important;" +
        "text-decoration: underline !important;" +
        "text-decoration-skip-ink: none;" +
        "}" +
        'button[data-oc-mnemonic="1"] span.accesskey {' +
        "color: " + MNEMONIC_COLOR + " !important;" +
        "text-decoration: underline !important;" +
        "}";
      root.appendChild(style);
    }
    var acceptDone = markMnemonic(acceptBtn, "o", force);
    var cancelDone = markMnemonic(cancelBtn, "c", force);
    return acceptDone && cancelDone;
  }

  var dialogObserver = {
    observe: function (subject) {
      try {
        var doc = subject && subject.document;
        if (
          !doc ||
          !doc.location ||
          doc.location.href.indexOf(
            "chrome://global/content/commonDialog.xhtml"
          ) !== 0
        ) {
          return;
        }
        appendStyle(doc, "oc-dialog-tokens", DIALOG_CSS);
        doc.addEventListener(
          "keydown",
          function (event) {
            if (
              event.ctrlKey ||
              event.metaKey ||
              event.altKey ||
              event.shiftKey
            ) {
              return;
            }
            var target = event.target;
            if (
              target &&
              (target.tagName === "INPUT" || target.tagName === "TEXTAREA")
            ) {
              return;
            }
            var dialog = doc.getElementById("commonDialog");
            if (!dialog || !event.key) {
              return;
            }
            var key = event.key.toLowerCase();
            try {
              if (key === "o") {
                event.preventDefault();
                dialog.acceptDialog();
              } else if (key === "c") {
                event.preventDefault();
                dialog.cancelDialog();
              }
            } catch (e) {}
          },
          true
        );
        // Bare setInterval/setTimeout do not exist in the AutoConfig
        // scope; use the dialog window's timers instead.
        var view = doc.defaultView;
        var tries = 0;
        var timer = view.setInterval(function () {
          var dialog = doc.getElementById("commonDialog");
          var done = false;
          try {
            done = dialog && decorate(dialog, tries > 100);
          } catch (e) {}
          if (done || ++tries > 200) {
            view.clearInterval(timer);
          }
        }, 50);
      } catch (e) {
      }
    },
  };
  observerService().addObserver(
    dialogObserver,
    "chrome-document-global-created",
    false
  );
})();
