// The devlog status view in a pane beside the chat, kept current. Read-only: it
// runs `devlog.sh status` and nothing else. /devlog-pane hides or shows it.
import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register, Timer } from 'claude-code'

import type { DevlogPaneView } from '../types'

const PANE = 'devlog'
const TITLE = 'devlog'
// Kept in $.store across sessions: the person hid the pane.
const CLOSED = 'closed'

// A burst of tool calls runs the script at most once a second, the first run
// waiting a moment so the burst's calls fold into it.
const SETTLE_MS = 250
const MIN_GAP_MS = 1000
// Drawing the pane (it was shown, or the terminal resized) refreshes a view
// older than this.
const STALE_MS = 5000

// Change the tag when DevlogPaneView's fields change.
const view = atom({ plugin: 'devlog', key: 'view' } as const, null, {
  shape: 'view-2',
})

// Scheduling only, so a hot reload losing these costs nothing.
let timer: Timer | undefined
let running = false
let again = false
let lastRunAt = -Infinity

/** The status command for this session: the plugin's own script, asked for the
 *  session's current ticket (recorded in scratch by /devlog:ticket), else the
 *  repo's. */
export function statusArgv(root: string, session: string): string[] {
  return ['bash', `${root}/scripts/devlog.sh`, 'status', `--session=${session}`]
}

async function refresh($: EngineInterface): Promise<void> {
  if (running) {
    again = true
    return
  }
  running = true
  try {
    let next: DevlogPaneView
    try {
      const argv = statusArgv($.plugin.root, await $.session.id())
      // The project directory, not wherever a shell `cd` has taken the session.
      const cwd = await $.session.root()
      const ran = await $.process.run(argv, { cwd, timeoutMs: 10_000 })
      const text = ran.stdout.trimEnd()
      next =
        ran.exitCode === 0 || text !== ''
          ? { text }
          : { text, error: ran.stderr.trim() || `exit ${ran.exitCode}` }
    } catch (err) {
      next = { text: '', error: err instanceof Error ? err.message : String(err) }
    }
    await update($, view, () => next)
  } catch (err) {
    $.ui.log(`devlog pane: refresh failed: ${String(err)}`, { to: 'debug' })
  } finally {
    running = false
    lastRunAt = await $.clock.now().catch(() => lastRunAt)
    if (again) {
      again = false
      await schedule($)
    }
  }
}

/** Refreshes soon: once the burst settles, and no sooner than a second after
 *  the last run. A refresh already waiting takes this one in. */
async function schedule($: EngineInterface): Promise<void> {
  if (timer !== undefined) return
  const now = await $.clock.now()
  if (timer !== undefined) return
  const wait = Math.max(SETTLE_MS, lastRunAt + MIN_GAP_MS - now)
  timer = $.clock.after(wait, () => {
    timer = undefined
    void refresh($)
  })
}

async function isOpen($: EngineInterface): Promise<{ isOpen: boolean; isPlaced: boolean }> {
  const pane = (await $.ui.panes()).find(one => one.id === PANE)
  return { isOpen: pane !== undefined, isPlaced: pane?.isPlaced ?? false }
}

type Line =
  | { kind: 'repo' | 'path' | 'warning' | 'title' | 'meta' | 'text' | 'note'; text: string }
  | { kind: 'section'; text: string; count: number }
  | { kind: 'item'; id: string; text: string }

/** The status output as lines to draw: blank lines dropped, an item's
 *  continuation lines joined to it, each section heading with its item count
 *  (a capped list's `+N more` counted in). The repo synopsis's lines (`repo:`,
 *  `branch:`, `state:`, `path:`) are read only above the first heading. Design
 *  lines take `Q` (an open question, then its time) and `Open point` as their
 *  ids. The Follow-ups section is left out (/devlog:status still shows it). */
export function parse(output: string): Line[] {
  const lines: Line[] = []
  let section: Extract<Line, { kind: 'section' }> | undefined
  let header = true
  let skipping = false
  for (const raw of output.split('\n')) {
    const last = lines[lines.length - 1]
    if (raw.trim() === '') continue
    if (skipping && (raw.startsWith('- ') || /^\s+\S/.test(raw) || /^\+\d+ more$/.test(raw))) continue
    skipping = false
    if (raw === '### Follow-ups') {
      header = false
      section = undefined
      skipping = true
      continue
    }
    if (/^\s+\S/.test(raw) && last?.kind === 'item') {
      last.text += ' ' + raw.trim()
      continue
    }
    if (header && /^(repo|branch|state):/.test(raw)) lines.push({ kind: 'repo', text: raw })
    else if (header && raw.startsWith('path:')) lines.push({ kind: 'path', text: raw.slice(5).trim() })
    else if (raw.startsWith('warning:')) lines.push({ kind: 'warning', text: raw })
    else if (raw.startsWith('## ')) {
      header = false
      section = undefined
      lines.push({ kind: 'title', text: raw.slice(3) })
    } else if (raw.startsWith('status:') && last?.kind === 'title') lines.push({ kind: 'meta', text: raw })
    else if (raw.startsWith('### ')) {
      header = false
      section = { kind: 'section', text: raw.slice(4), count: 0 }
      lines.push(section)
    } else if (raw.startsWith('- ')) {
      const [, id, rest] =
        /^- ([A-Z]+\d+(?:\.\d+)*|Q(?= \d{4}-\d\d-\d\d)|Open point):?\s+(.*)$/.exec(raw) ?? []
      lines.push({ kind: 'item', id: id ?? '•', text: rest ?? raw.slice(2) })
      if (section !== undefined) section.count++
    } else if (/^\+\d+ more$/.test(raw)) {
      lines.push({ kind: 'text', text: raw })
      if (section !== undefined) section.count += parseInt(raw.slice(1), 10)
    } else if (/^Inbox: \d+ open$/.test(raw)) lines.push({ kind: 'note', text: raw })
    else lines.push({ kind: 'text', text: raw })
  }
  return lines
}

/** A path made to fit `width` columns: its higher-level elements, from the
 *  top down, cut to one letter each (a dot-name keeps its dot) until it fits.
 *  The last element is kept whole, so a path can still come out longer. */
export function fitPath(path: string, width: number): string {
  const parts = path.split('/')
  let i = 0
  while (parts.join('/').length > width && i < parts.length - 1) {
    const part = parts[i] ?? ''
    parts[i] = part.startsWith('.') ? part.slice(0, 2) : part.slice(0, 1)
    i++
  }
  return parts.join('/')
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'devlog-pane',
      description: 'Show or hide the devlog status pane',
      immediate: true,
    })
    void refresh($)
    if (e.isInteractive && (await $.store.get(CLOSED)) !== true) {
      // Unasked: placed from 144 columns (110 once the person has opened it),
      // waiting undrawn below that.
      $.ui.open({ id: PANE, title: TITLE }).catch(() => undefined)
    }
    return next(e)
  })

  on('command.run', { command: 'devlog-pane' }, async $ => {
    const pane = await isOpen($)
    if (pane.isOpen && pane.isPlaced) {
      await $.ui.close({ id: PANE })
      await $.store.set(CLOSED, true)
      return { text: 'devlog pane hidden; /devlog-pane shows it again (it stays hidden in new sessions until then).' }
    }
    await $.store.delete(CLOSED)
    const opened = await $.ui.open({ id: PANE, title: TITLE })
    void refresh($)
    return {
      text: opened.isPlaced ? 'devlog pane shown; /devlog-pane hides it.' : `devlog pane opened but not drawn: ${opened.reason}`,
    }
  })

  // The person's own close (the close mark, or Escape) is remembered like the
  // command's; an unload (the plugin reloading or removed) is not.
  on('ui.close', { id: PANE }, async ($, e, next) => {
    const closed = await next(e)
    if (e.origin.kind === 'person') await $.store.set(CLOSED, true)
    return closed
  })

  // A devlog command's own shell lines (resume, sync, the current ticket) may
  // have changed files.
  on('prompt.submit', async ($, e, next) => {
    const entered = await next(e)
    if ('drop' in entered && entered.drop !== undefined) return entered
    if (e.command?.name.startsWith('devlog:')) await schedule($)
    return entered
  })

  // Skills run devlog's shell lines as they load; any other tool counts only
  // when it ran something that could write.
  on('tool.call', async ($, e, next) => {
    const ran = await next(e)
    if (ran.deny !== undefined) return ran
    if (e.tool === 'Skill' || ran.isReadOnly !== true) await schedule($)
    return ran
  })

  on('turn.complete', async ($, e, next) => {
    const done = await next(e)
    await schedule($)
    return done
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Text } = $.ui.resolve(e)
    const shown = await read($, view)

    // Drawn means shown: refresh a view that may be out of date.
    const now = await $.clock.now()
    if (!running && timer === undefined && now - lastRunAt > STALE_MS) void schedule($)

    if (shown === null) return <Text dimColor>Reading devlog status…</Text>
    if (shown.error !== undefined && shown.text === '') {
      return <Text color="error">devlog status failed: {shown.error}</Text>
    }

    const lines = parse(shown.text)
    const columns = Number.isFinite(e.props.bodyColumns) ? Math.floor(e.props.bodyColumns) : Infinity
    return (
      <Box flexDirection="column">
        {lines.map((line, i) => {
          switch (line.kind) {
            case 'repo':
              return <Text bold={line.text.startsWith('repo:')}>{line.text}</Text>
            case 'path':
              return <Text>{`path: ${fitPath(line.text, columns - 'path: '.length)}`}</Text>
            case 'warning':
              return <Text color="warning">{line.text}</Text>
            case 'title':
              return (
                <Box marginTop={i === 0 ? 0 : 1}>
                  <Text weight="bold" size="heading">
                    {line.text}
                  </Text>
                </Box>
              )
            case 'meta':
              return <Text dimColor>{line.text}</Text>
            case 'section':
              return (
                <Box marginTop={1}>
                  <Text weight="bold">
                    {line.text}
                    {line.count > 0 && <Text dimColor> · {String(line.count)}</Text>}
                  </Text>
                </Box>
              )
            case 'item':
              return (
                <Box flexDirection="row">
                  <Box flexShrink={0}>
                    <Text color="suggestion">{line.id} </Text>
                  </Box>
                  <Box flexGrow={1} flexShrink={1}>
                    <Text>{line.text}</Text>
                  </Box>
                </Box>
              )
            case 'note':
              return (
                <Box marginTop={1}>
                  <Text dimColor>{line.text}</Text>
                </Box>
              )
            case 'text':
              return <Text>{line.text}</Text>
          }
        })}
      </Box>
    )
  })
}
