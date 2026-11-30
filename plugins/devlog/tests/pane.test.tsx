import { expect, mock, test } from 'claude-code/testing'
import type { On } from 'claude-code'

import { fitPath, parse } from '../hooks/pane'

const SAMPLE = [
  'repo: acme/claude-devlog',
  'branch: dl-1-work',
  'state: dirty (2 uncommitted) · ahead 1 of origin/dl-1-work',
  'path: ~/src/work/clients/acme/claude-devlog',
  'warning: on branch main, ticket DL-1 is on dl-1-work',
  '',
  '## DL-1 — devlog development',
  'status: active · workspace: personal',
  '',
  '### Where I am',
  'Halfway through the pane.',
  '',
  '### Todo',
  '- T4 Inbox to ticket',
  '  with a continuation line',
  '- T6 Document paths',
  '',
  '### Ideas',
  '- I2 Colour the state line',
  '',
  '### Follow-ups',
  '- F3 Tidy the usage text',
  '  after the release',
  '',
  '### Reviews',
  '- R1 code-review · 2 open',
  '',
  '### Design',
  'spec: accepted 2026-11-23 · D6 · planned 3 open, 1 done',
  '- Q 2026-11-23 14:05 are intervals ever 15-minute?',
  '- Open point: who owns the import job?',
  '- V2 Import invalidation reaches one instance only (from D5)',
  '+4 more',
  '',
  'Inbox: 2 open',
].join('\n')

const SESSION = '0b6c7f9e-3d2a-4c51-9e8f-1a2b3c4d5e6f'

const PANE = {
  plugin: 'devlog',
  component: 'Pane',
  requestId: 'devlog',
  props: {
    title: 'devlog',
    isFocused: false,
    bodyColumns: 50,
    placement: 'dock',
    scroll: { offset: 0, bodyRows: 30 },
    view: {},
  },
} as const

/** The engine beneath the plugin: each run of the status script recorded. */
function engine(on: On, options: { closed?: boolean } = {}) {
  const runs: { argv: readonly string[]; cwd: string | undefined }[] = []
  const opened: string[] = []
  const clock = mock.clock(on, { now: 100_000 })
  mock.store(on, options.closed ? { closed: true } : {})
  let isOpen = false
  on('command.register', () => ({ value: { command: 'devlog-pane' } }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  // A shell `cd` moved the session; the project directory stays put.
  on('session.cwd', () => ({ value: '/repo/sub' }))
  on('session.root', () => ({ value: '/repo' }))
  on('session.id', () => ({ value: SESSION }))
  on('ui.open', (_, e) => {
    opened.push(e.id)
    isOpen = true
    return { value: { isPlaced: true } }
  })
  on('ui.close', () => {
    isOpen = false
    return { value: undefined }
  })
  on('ui.panes', () => ({
    value: isOpen ? [{ id: 'devlog', title: 'devlog', isShown: true, isFocused: false, isPlaced: true }] : [],
  }))
  on('process.run', (_, e) => {
    runs.push({ argv: e.argv, cwd: e.init?.cwd })
    return { value: { exitCode: 0, stdout: SAMPLE, stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  on('prompt.submit', (_, e) => ({ text: e.text }))
  on('tool.call', () => ({ result: {} }))
  return { runs, opened, clock, isOpen: () => isOpen }
}

const start = { cwd: '/repo', surface: 'terminal', isInteractive: true } as const
const toggle = {
  command: 'devlog-pane',
  args: '',
  origin: { kind: 'composer' },
  presentation: { isFullscreen: true, columns: 160 },
} as const

test('the pane draws the status on every surface', async ($, on) => {
  const { runs, opened, clock } = engine(on)
  await $.session.start(start)
  await clock.settle()

  expect(opened).toEqual(['devlog'])
  expect(runs.length).toBe(1)

  for (const surface of ['terminal', 'desktop', 'vscode', 'mobile'] as const) {
    const ui = await $.ui.mount({ ...PANE, surface })
    expect((await ui.find({ type: 'Text', text: /^warning:/ }))?.text).toBe(
      'warning: on branch main, ticket DL-1 is on dl-1-work',
    )
    expect(await ui.find({ type: 'Text', text: 'DL-1 — devlog development' })).toBeDefined()
    expect((await ui.find({ type: 'Text', text: /^Todo/ }))?.text).toBe('Todo · 2')
    expect((await ui.find({ type: 'Text', text: /^Inbox to ticket/ }))?.text).toBe(
      'Inbox to ticket with a continuation line',
    )
    await ui.unmount()
  }
})

test('the design section draws its lines as items, counting the ones left out', async ($, on) => {
  const { clock } = engine(on)
  await $.session.start(start)
  await clock.settle()

  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  expect((await ui.find({ type: 'Text', text: /^Design/ }))?.text).toBe('Design · 7')
  expect(await ui.find({ type: 'Text', text: /^spec: accepted 2026-11-23/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: 'Q ' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: '2026-11-23 14:05 are intervals ever 15-minute?' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: 'Open point ' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: 'who owns the import job?' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: 'V2 ' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: '+4 more' })).toBeDefined()
  await ui.unmount()
})

test('the pane leaves out the Follow-ups section, keeping the sections around it', async ($, on) => {
  const { clock } = engine(on)
  await $.session.start(start)
  await clock.settle()

  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /^Follow-ups/ })).toBeUndefined()
  expect(await ui.find({ type: 'Text', text: /Tidy the usage text/ })).toBeUndefined()
  expect((await ui.find({ type: 'Text', text: /^Ideas/ }))?.text).toBe('Ideas · 1')
  expect((await ui.find({ type: 'Text', text: /^Reviews/ }))?.text).toBe('Reviews · 1')
  await ui.unmount()
})

test('a Follow-ups section is dropped with its items, continuation lines and cap line', () => {
  const lines = parse(
    ['## DL-1', '### Ideas', '- I1 one', '### Follow-ups', '- F1 two', '  more of two', '+3 more', 'Inbox: 1 open'].join(
      '\n',
    ),
  )
  expect(lines.map(line => line.kind)).toEqual(['title', 'section', 'item', 'note'])
  expect(lines[1]).toEqual({ kind: 'section', text: 'Ideas', count: 1 })
})

test("status runs the plugin's own script for the session's ticket, in the project directory", async ($, on) => {
  const { runs, clock } = engine(on)
  await $.session.start(start)
  await clock.settle()

  const run = runs[0]
  expect(run?.argv[0]).toBe('bash')
  expect(run?.argv[1]?.endsWith('/scripts/devlog.sh')).toBe(true)
  expect(run?.argv.slice(2)).toEqual(['status', `--session=${SESSION}`])
  expect(run?.cwd).toBe('/repo')
})

test('a devlog command refreshes the pane', async ($, on) => {
  const { runs, clock } = engine(on)
  await $.session.start(start)
  await clock.advance(5000)
  const before = runs.length

  await $.prompt.submit({
    text: '/devlog:ticket DL-2',
    command: { name: 'devlog:ticket', args: 'DL-2' },
    wait: false,
    origin: { kind: 'composer' },
  })
  await clock.advance(2000)
  expect(runs.length - before).toBe(1)
  expect(runs.at(-1)?.argv.slice(2)).toEqual(['status', `--session=${SESSION}`])
})

test('a burst of tool calls runs the script once', async ($, on) => {
  const { runs, clock } = engine(on)
  await $.session.start(start)
  await clock.advance(5000)
  const before = runs.length

  for (let i = 0; i < 5; i++) await $.tool.call({ tool: 'Bash', command: 'touch x' })
  await clock.advance(2000)

  expect(runs.length - before).toBe(1)
})

test('/devlog-pane hides the pane, and a hidden pane stays shut next session', async ($, on) => {
  const { opened, clock, isOpen } = engine(on, { closed: true })
  await $.session.start(start)
  await clock.settle()
  expect(opened).toEqual([])

  const shown = await $.command.run(toggle)
  expect(shown.text).toBe('devlog pane shown; /devlog-pane hides it.')
  expect(isOpen()).toBe(true)

  const hidden = await $.command.run(toggle)
  expect(hidden.text?.startsWith('devlog pane hidden')).toBe(true)
  expect(isOpen()).toBe(false)

  // The hide is kept in the store: the next start leaves the pane shut.
  await $.session.start(start)
  await clock.settle()
  expect(opened).toEqual(['devlog'])
})

test('drawing a stale pane refreshes it', async ($, on) => {
  const { runs, clock } = engine(on)
  await $.session.start(start)
  await clock.settle()
  expect(runs.length).toBe(1)

  // Shown again a while later: the drawing asks for a fresh run.
  await clock.advance(10_000)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  await clock.advance(1000)
  expect(runs.length).toBe(2)
  expect(await ui.find({ type: 'Text', text: /^repo:/ })).toBeDefined()
  await ui.unmount()
})

test('the header shows the repo (bold), branch, state and path, undimmed, the path cut to fit the pane', async ($, on) => {
  const { clock } = engine(on)
  await $.session.start(start)
  await clock.settle()

  const wide = await $.ui.mount({ ...PANE, surface: 'terminal' })
  const repo = await wide.find({ type: 'Text', text: 'repo: acme/claude-devlog' })
  const branch = await wide.find({ type: 'Text', text: 'branch: dl-1-work' })
  const state = await wide.find({ type: 'Text', text: /^state: dirty \(2 uncommitted\) · ahead 1/ })
  const path = await wide.find({ type: 'Text', text: /^path:/ })
  expect(path?.text).toBe('path: ~/src/work/clients/acme/claude-devlog')
  // The repo line is bold; none of the header lines is dimmed.
  expect(repo?.props.bold).toBe(true)
  for (const line of [branch, state, path]) expect(line?.props.bold).toBeFalsy()
  for (const line of [repo, branch, state, path]) expect(line?.props.dimColor).toBeFalsy()
  await wide.unmount()

  const narrow = await $.ui.mount({ ...PANE, surface: 'terminal', props: { ...PANE.props, bodyColumns: 30 } })
  expect((await narrow.find({ type: 'Text', text: /^path:/ }))?.text).toBe('path: ~/s/w/c/a/claude-devlog')
  await narrow.unmount()
})

test('a path is cut from the top down, only as far as it must be', () => {
  const path = '~/src/work/clients/acme/claude-devlog'
  expect(fitPath(path, 80)).toBe(path)
  expect(fitPath(path, 30)).toBe('~/s/w/c/acme/claude-devlog')
  expect(fitPath(path, 24)).toBe('~/s/w/c/a/claude-devlog')
  expect(fitPath('/Users/me/.cache/devlog/repo', 16)).toBe('/U/m/.c/d/repo')
  // The last element stays whole even when nothing else fits.
  expect(fitPath('/a/very-long-repository-name', 10)).toBe('/a/very-long-repository-name')
})

test('header lines are read only above the first heading', () => {
  const lines = parse(['path: /x/y', 'state: clean', '## DL-1', '### Where I am', 'path: not a header'].join('\n'))
  expect(lines.map(line => line.kind)).toEqual(['path', 'repo', 'title', 'section', 'text'])
})
