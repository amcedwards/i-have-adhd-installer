import type { Register } from 'claude-code'

const FLAG_NAME = '.i-have-adhd-always'
const LABEL = 'ADHD mode'

// Same lookup the installer and the hook use: $CLAUDE_CONFIG_DIR, else ~/.claude.
async function flagPath($: any): Promise<string> {
  const dir = (await $.env.get('CLAUDE_CONFIG_DIR')) || `${(await $.env.get('HOME')) ?? ''}/.claude`
  return `${dir}/${FLAG_NAME}`
}

export const register: Register = on => {
  let isOnForSession = true

  on('prompt.submit', ($, e, next) => {
    const text = e.text.trim().toLowerCase()

    if (text === 'stop adhd mode' || text === 'normal mode') {
      isOnForSession = false
    }

    return next(e)
  })

  on('ui.render', { component: 'StatusLine' }, async ($, e, next) => {
    let hasFlag = false

    try {
      await $.fs.stat(await flagPath($))
      hasFlag = true
    } catch {
      hasFlag = false
    }

    if (!hasFlag || !isOnForSession || e.props.isManaged) {
      return next(e)
    }

    const text = e.props.text
    const joined = text ? `${text} · ${LABEL}` : LABEL

    return next({ ...e, props: { ...e.props, text: joined } })
  })

  on('ui.render', { component: 'BesidePrompt' }, async ($, e, next) => {
    let hasFlag = false

    try {
      await $.fs.stat(await flagPath($))
      hasFlag = true
    } catch {
      hasFlag = false
    }

    if (!hasFlag || !isOnForSession || e.props.maxColumns < 9) {
      return next(e)
    }

    const { Box, Text } = $.ui.resolve(e)

    return (
      <Box backgroundColor="#27345a" paddingX={1} alignItems="center" marginBottom={0.2}>
        <Text color="#8db4ff" weight="semibold">
          {'\u26A1 ADHD'}
        </Text>
      </Box>
    )
  })
}
