import type { Register } from 'claude-code'

const FLAG_NAME = '.i-have-adhd-always'
const LABEL = '\u26A1 ADHD'
const CACHE_MS = 2000
// "stop adhd mode", "Normal mode.", "normal mode please". Nothing longer.
const STOP = /^\s*(stop adhd mode|normal mode)\s*[.!]?\s*(please)?\s*[.!]?\s*$/i

// Same lookup the installer and the hook use: $CLAUDE_CONFIG_DIR, else ~/.claude.
async function flagPath($: any): Promise<string | null> {
  const configDir = await $.env.get('CLAUDE_CONFIG_DIR')
  if (configDir) return `${configDir}/${FLAG_NAME}`
  const home = await $.env.get('HOME')
  return home ? `${home}/.claude/${FLAG_NAME}` : null
}

let isOnForSession = true
let cache = { at: 0, value: false }

// True while the flag file exists and the user has not turned the mode off.
// The file check is cached so a render does not hit the disk every time.
// Top level on purpose: the engine only follows `$` into top-level functions.
async function isActive($: any): Promise<boolean> {
  if (!isOnForSession) return false

  const now = Date.now()
  if (now - cache.at < CACHE_MS) return cache.value

  let value = false
  try {
    const path = await flagPath($)
    if (path) {
      await $.fs.stat(path)
      value = true
    }
  } catch {
    value = false
  }
  cache = { at: now, value }
  return value
}

export const register: Register = on => {
  // Pinned status text: shows on any surface that draws one (desktop included).
  on('session.start', async ($, e, next) => {
    if (await isActive($)) $.ui.status(LABEL)
    return next(e)
  })

  on('prompt.submit', ($, e, next) => {
    if (STOP.test(e.text)) {
      isOnForSession = false
      $.ui.status(undefined)
    }
    return next(e)
  })

  on('ui.render', { component: 'StatusLine' }, async ($, e, next) => {
    if (e.props.isManaged || !(await isActive($))) return next(e)

    const text = e.props.text
    const joined = text ? `${text} · ${LABEL}` : LABEL
    return next({ ...e, props: { ...e.props, text: joined } })
  })
}
