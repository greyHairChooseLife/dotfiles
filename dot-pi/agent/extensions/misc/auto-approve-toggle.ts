import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

// The permission system keeps auto-approve in memory and exposes no getter, so
// this mirrors it: seeded from --auto-approve, and set whenever an ask is
// actually auto-approved. A stale mirror costs one press: sending the state it
// is already in changes nothing, and the next press flips for real.
const COMMAND = "permission-system:auto-approve";
const FLAG = "auto-approve";

export default function (pi: ExtensionAPI) {
  let enabled = false;

  pi.on("session_start", () => {
    enabled = pi.getFlag(FLAG) === true;
  });

  pi.events.on("permissions:decision", (event) => {
    const resolution = (event as { resolution?: string } | undefined)?.resolution;
    if (resolution === "auto_approved") enabled = true;
  });

  pi.registerShortcut("alt+space", {
    description: "Toggle permission auto-approve for this session",
    handler: async (ctx: ExtensionContext) => {
      if (!pi.getCommands().some((command) => command.name === COMMAND)) {
        ctx.ui.notify("The permission system extension is not loaded", "warning");
        return;
      }

      // Dispatch the command instead of touching state directly: only the
      // permission system owns auto-approve, and the command also updates the
      // status bar and reports the resulting scopes.
      const next = enabled ? "off" : "on";
      try {
        await pi.sendUserMessage(`/${COMMAND} ${next}`, { expandPromptTemplates: true });
        enabled = next === "on";
      } catch (error) {
        ctx.ui.notify(
          `auto-approve: ${error instanceof Error ? error.message : String(error)}`,
          "error",
        );
      }
    },
  });
}
