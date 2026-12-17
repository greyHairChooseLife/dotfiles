/**
 * Thinking Level Shortcuts
 *
 * Adjust the session thinking level with wrap-around:
 *   alt+h  — previous (lower) level
 *   alt+l  — next (higher) level
 */

import { getSupportedThinkingLevels } from "@earendil-works/pi-ai/models";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  function step(direction: -1 | 1, ctx: ExtensionContext): void {
    const model = ctx.model;
    if (!model?.reasoning) return;

    const levels = getSupportedThinkingLevels(model);
    if (levels.length === 0) return;

    const current = pi.getThinkingLevel();
    const currentIndex = levels.indexOf(current);
    const nextIndex =
      currentIndex === -1
        ? direction === 1
          ? 0
          : levels.length - 1
        : (currentIndex + direction + levels.length) % levels.length;

    pi.setThinkingLevel(levels[nextIndex]);
  }

  pi.registerShortcut("alt+h", {
    description: "Previous thinking level (wraps)",
    handler: (ctx) => step(-1, ctx),
  });

  pi.registerShortcut("alt+l", {
    description: "Next thinking level (wraps)",
    handler: (ctx) => step(1, ctx),
  });
}
