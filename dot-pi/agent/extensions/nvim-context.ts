import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  pi.on("before_agent_start", async (event) => {
    const server = process.env.PI_NVIM_SERVER || process.env.NVIM;
    if (!server) return;

    event.systemPromptOptions.sections = {
      ...event.systemPromptOptions.sections,
      nvim_session:
        `<nvim>\nrunning inside the internal terminal of this Neovim instance.\nserver=${server}\n</nvim>`,
    };
  });
}
