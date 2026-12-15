// The leader key in the editor page: follows the keys typed after it. The list of keys comes from the app, which also shows them.

/** Keys that stand for the user's own Vim key sequences: characters no keyboard types. */
const vimKey = (i) => String.fromCharCode(0xe000 + i)

const MODIFIERS = new Set(['Shift', 'Control', 'Alt', 'Meta', 'CapsLock', 'Fn', 'Dead'])
const NAMES = { Tab: '<tab>', Enter: '<cr>' }

export function createLeader({ post, run, map, press, config, place }) {
  let typed = null // the keys so far, while a sequence is typed
  let where = null

  const usable = (entry) => (where === 'preview'
    ? entry.id && !entry.text && entry.modes.includes('n')
    : entry.modes.includes(where))
  const show = () => post({ type: 'leader', keys: typed, visual: where === 'v', preview: where === 'preview' })
  const cancel = () => { if (typed) { typed = null; show() } }

  return {
    cancel,
    /** Gives each Vim key sequence of the map a key of its own. Done again whenever the mappings are cleared. */
    defineVimKeys(c) {
      if (!c) return
      c.entries.forEach((entry, i) => {
        if (entry.rhs == null) return
        if (entry.modes.includes('n')) map(vimKey(i), entry.rhs, entry.remap, 'normal')
        if (entry.modes.includes('v')) map(vimKey(i), entry.rhs, entry.remap, 'visual')
      })
    },
    /** True when the key was used here and must go no further. */
    key(e) {
      const c = config()
      if (!c || MODIFIERS.has(e.key)) return false
      const modified = e.metaKey || e.ctrlKey || e.altKey
      if (!typed) {
        if (modified || e.repeat || e.isComposing || e.key !== c.key) return false
        where = place(e.target)
        if (!where) return false
        typed = []
        show()
        return true
      }
      if (modified) { cancel(); return false }
      if (e.key === 'Escape') { cancel(); return true }
      if (e.key === 'Backspace') {
        if (typed.length) { typed = typed.slice(0, -1); show() } else cancel()
        return true
      }
      const keys = [...typed, NAMES[e.key] || e.key]
      const begins = (entry) => keys.every((k, i) => entry.keys[i] === k)
      const found = c.entries.filter((entry) => usable(entry) && begins(entry))
      const exact = found.find((entry) => entry.keys.length === keys.length)
      if (exact) {
        cancel()
        if (exact.id) run(exact.id)
        else press(vimKey(c.entries.indexOf(exact)))
      } else if (found.length) {
        typed = keys
        show()
      } else cancel()
      return true
    },
  }
}
