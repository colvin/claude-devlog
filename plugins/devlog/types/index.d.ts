/** One run of `devlog.sh status`: its output, or why it could not run. */
export type DevlogPaneView = {
  /** The script's stdout (markdown-ish text). */
  text: string
  /** Why the run failed, when it did. */
  error?: string
}

declare module 'claude-code' {
  interface PluginState {
    devlog: {
      /** The status pane's latest run of `devlog.sh status`; null before the first. */
      view: Shaped<DevlogPaneView | null>
    }
  }
}
