// Migrated from the profile user.js (system level via AutoConfig).
// Telemetry, studies, reporting, AI, sponsored content, passwords,
// autofill, notification permissions. Every entry uses pref(), which
// matches user.js semantics: applied at each startup, changeable
// during the session, reset on the next start.

// Telemetry, studies, reporting
pref("app.shield.optoutstudies.enabled", false);
pref("app.normandy.enabled", false);
pref("toolkit.telemetry.enabled", false);
pref("toolkit.telemetry.unified", false);
pref("toolkit.telemetry.archive.enabled", false);
pref("toolkit.telemetry.newProfilePing.enabled", false);
pref("toolkit.telemetry.shutdownPingSender.enabled", false);
pref("toolkit.telemetry.firstShutdownPing.enabled", false);
pref("toolkit.telemetry.server", "data:,");
pref("datareporting.healthreport.uploadEnabled", false);
pref("datareporting.policy.dataSubmissionEnabled", false);
pref("datareporting.usage.uploadEnabled", false);
pref("browser.search.serpEventTelemetryCategorization.enabled", false);
pref("browser.crashReports.unsubmittedCheck.autoSubmit2", false);
pref("browser.tabs.crashReporting.sendReport", false);
pref("browser.newtabpage.activity-stream.telemetry.privatePing.enabled", false);
pref("browser.newtabpage.activity-stream.telemetry", false);
pref("browser.newtabpage.activity-stream.feeds.telemetry", false);

// AI, Smart Window, ML
pref("browser.ml.enable", false);
pref("browser.ml.chat.enabled", false);
pref("browser.ml.chat.menu", false);
pref("browser.ml.chat.page", false);
pref("browser.ml.chat.sidebar", false);
pref("browser.ml.chat.shortcuts", false);
pref("browser.ml.linkPreview.enabled", false);
pref("browser.ml.pageAssist.enabled", false);
pref("browser.smartwindow.enabled", false);
pref("browser.smartwindow.actionsToolbar.enabled", false);
pref("browser.smartwindow.agent.enabled", false);
pref("browser.smartwindow.agent.toolbar.enabled", false);
pref("browser.smartwindow.agent.suggestions.enabled", false);
pref("browser.smartwindow.autoTabGrouping.enabled", false);
pref("browser.smartwindow.autoTabGrouping.preloadModels", false);
pref("browser.smartwindow.smartformfill.enabled", false);
pref("browser.smartwindow.memories.generateFromHistory", false);
pref("browser.smartwindow.memories.generateFromConversation", false);
pref("browser.tabs.groups.smart.enabled", false);
pref("browser.tabs.groups.smart.userEnabled", false);
pref("browser.tabs.groups.smart.searchTopicEnabled", false);
pref("browser.preferences.aiControls", false);

// New tab recommendations, sponsored content, Pocket feed
pref("browser.newtabpage.activity-stream.discoverystream.enabled", false);
pref("browser.newtabpage.activity-stream.feeds.section.topstories", false);
pref("browser.newtabpage.activity-stream.feeds.section.highlights", false);
pref("browser.newtabpage.activity-stream.feeds.snippets", false);
pref("browser.newtabpage.activity-stream.showSponsored", false);
pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
pref("browser.newtabpage.activity-stream.showSponsoredCheckboxes", false);
pref("browser.newtabpage.activity-stream.section.highlights.includePocket", false);
pref("browser.newtabpage.activity-stream.section.highlights.includeVisited", false);
pref("browser.newtabpage.activity-stream.section.highlights.includeBookmarks", false);
pref("browser.newtabpage.activity-stream.section.highlights.includeDownloads", false);
pref("browser.newtabpage.activity-stream.discoverystream.sections.cards.enabled", false);
pref("browser.newtabpage.activity-stream.discoverystream.reportAds.enabled", false);
pref("browser.newtabpage.activity-stream.discoverystream.sections.personalization.inferred.user.enabled", false);
pref("browser.newtabpage.activity-stream.asrouter.userprefs.cfr.addons", false);
pref("browser.newtabpage.activity-stream.asrouter.userprefs.cfr.features", false);
pref("browser.topsites.contile.enabled", false);
pref("browser.discovery.enabled", false);
pref("extensions.htmlaboutaddons.recommendations.enabled", false);
pref("browser.urlbar.quicksuggest.enabled", false);
pref("browser.urlbar.suggest.quicksuggest.all", false);
pref("browser.urlbar.suggest.quicksuggest.sponsored", false);
pref("browser.urlbar.suggest.quicksuggest.nonsponsored", false);
pref("browser.urlbar.suggest.weather", false);
pref("browser.urlbar.suggest.trending", false);
pref("browser.urlbar.suggest.recentsearches", false);
pref("browser.search.suggest.enabled", false);
pref("browser.search.suggest.enabled.private", false);
pref("browser.urlbar.suggest.searches", false);

// Passwords: never offer to save, never suggest generated passwords, no login autofill
pref("signon.rememberSignons", false);
pref("signon.generation.enabled", false);
pref("signon.autofillForms", false);
pref("signon.showAutoCompleteFooter", false);

// Form autofill: no credit card/address autofill or save prompts, no generic form history
pref("extensions.formautofill.creditCards.enabled", false);
pref("extensions.formautofill.creditCards.cvv.enabled", false);
pref("extensions.formautofill.addresses.enabled", false);
pref("extensions.formautofill.addresses.capture.enabled", false);
pref("browser.formfill.enable", false);

// Notifications: never ask for notification permission; block new requests silently
pref("permissions.default.desktop-notification", 2);
