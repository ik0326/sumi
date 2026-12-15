// Snippets: the user's (snippets.json) and the built-in Mermaid diagrams, and Mermaid's keywords and symbols.

// ---------- VS Code body -> CodeMirror snippet template ----------
const pad = (n) => String(n).padStart(2, '0')
const VARIABLES = {
  CURRENT_YEAR: (d) => String(d.getFullYear()),
  CURRENT_YEAR_SHORT: (d) => pad(d.getFullYear() % 100),
  CURRENT_MONTH: (d) => pad(d.getMonth() + 1),
  CURRENT_DATE: (d) => pad(d.getDate()),
  CURRENT_HOUR: (d) => pad(d.getHours()),
  CURRENT_MINUTE: (d) => pad(d.getMinutes()),
  CURRENT_SECOND: (d) => pad(d.getSeconds()),
}

/** Splits a body into text and fields: { text } | { stop, value } | { name, value }; value is undefined when not given. */
function parseBody(src) {
  let i = 0
  function run(nested) {
    const parts = []
    let text = ''
    const flush = () => { if (text) parts.push({ text }); text = '' }
    while (i < src.length) {
      const c = src[i]
      if (c === '\\' && /[$}\\]/.test(src[i + 1] || '')) { text += src[i + 1]; i += 2; continue }
      if (nested && c === '}') break
      if (c !== '$') { text += c; i++; continue }
      const plain = /^\$(?:(\d+)|([A-Za-z_]\w*))/.exec(src.slice(i))
      if (plain) {
        flush()
        i += plain[0].length
        parts.push(plain[1] ? { stop: +plain[1] } : { name: plain[2] })
        continue
      }
      const start = i
      const open = /^\$\{(?:(\d+)|([A-Za-z_]\w*))/.exec(src.slice(i))
      const field = open && (open[1] ? { stop: +open[1] } : { name: open[2] })
      if (open) {
        i += open[0].length
        if (src[i] === ':') { i++; field.value = run(true) }
        else if (src[i] === '|' && open[1]) {
          const m = /^\|((?:\\.|[^\\|])*)\|/.exec(src.slice(i))
          if (m) {
            i += m[0].length
            field.value = [{ text: /^(?:\\.|[^\\,])*/.exec(m[1])[0].replace(/\\(.)/g, '$1') }]
          }
        } else if (src[i] === '/') { // a transform: not supported, the field is kept as it is
          while (i < src.length && src[i] !== '}') i += src[i] === '\\' ? 2 : 1
        }
        if (src[i] === '}') { i++; flush(); parts.push(field); continue }
      }
      // Not a field after all: plain text.
      i = start + 1
      text += '$'
    }
    flush()
    return parts
  }
  return run(false)
}

/** The CodeMirror template for a VS Code snippet body. Dates are those of `now`. */
export function toTemplate(body, now = new Date()) {
  const parts = parseBody(body)
  const defaults = new Map()
  let last = 0
  const scan = (list) => {
    for (const p of list) {
      if (p.stop != null) {
        last = Math.max(last, p.stop)
        if (p.value && !defaults.has(p.stop)) defaults.set(p.stop, p.value)
      }
      if (p.value) scan(p.value)
    }
  }
  scan(parts)
  const names = new Map()
  // Text of a part without its own fields; `seen` stops a field that contains itself.
  const plain = (list, seen = []) => list.map((p) => {
    if (p.text != null) return p.text
    if (p.stop != null) {
      const value = p.value || defaults.get(p.stop)
      return value && !seen.includes(p.stop) ? plain(value, [...seen, p.stop]) : ''
    }
    if (VARIABLES[p.name]) return VARIABLES[p.name](now)
    return p.value ? plain(p.value, seen) : p.name
  }).join('')
  const escape = (s) => s.replace(/[{}]/g, '\\$&')
  // CodeMirror fields cannot hold braces or line breaks: such a default is plain text with the stop after it.
  const field = (n, text) => (/[{}\n]/.test(text) ? `${escape(text)}\${${n}}` : text ? `\${${n}:${text}}` : `\${${n}}`)
  const out = parts.map((p) => {
    if (p.text != null) return escape(p.text)
    if (p.stop != null) return field(p.stop, plain([{ stop: p.stop }]))
    if (VARIABLES[p.name]) return escape(VARIABLES[p.name](now))
    if (!names.has(p.name)) names.set(p.name, ++last)
    return field(names.get(p.name), p.value ? plain(p.value) : p.name)
  }).join('')
  // Without $0 the cursor ends after the text.
  const hasEnd = parts.some((p) => p.stop === 0)
  return hasEnd || !/\$\{\d/.test(out) ? out : out + '${0}'
}

// ---------- Built-in Mermaid diagrams ----------
const DIAGRAMS = [
  ['Flowchart', 'フローチャート', 'flowchart', `flowchart \${1|TD,LR|}
    A[\${2:Start}] --> B{\${3:OK?}}
    B -->|Yes| C[\${4:Done}]
    B -->|No| A`],
  ['Sequence diagram', 'シーケンス図', 'sequenceDiagram', `sequenceDiagram
    participant \${1:Client}
    participant \${2:Server}
    $1->>$2: \${3:Request}
    $2-->>$1: \${4:Response}`],
  ['ER diagram', 'ER 図', 'erDiagram', `erDiagram
    \${1:USER} ||--o{ \${2:ORDER} : \${3:places}
    $1 {
        int id PK
        string name
    }
    $2 {
        int id PK
        int user_id FK
    }`],
  ['Class diagram', 'クラス図', 'classDiagram', `classDiagram
    class \${1:Animal} {
        +String name
        +speak() void
    }
    class \${2:Dog}
    $1 <|-- $2`],
  ['State diagram', '状態遷移図', 'stateDiagram-v2', `stateDiagram-v2
    [*] --> \${1:Idle}
    $1 --> \${2:Running} : \${3:start}
    $2 --> [*]`],
  ['Gantt chart', 'ガントチャート', 'gantt', `gantt
    title \${1:Schedule}
    dateFormat YYYY-MM-DD
    section \${2:Phase 1}
    \${3:Design} :a1, $CURRENT_YEAR-$CURRENT_MONTH-$CURRENT_DATE, 5d
    \${4:Build} :after a1, 10d`],
  ['Pie chart', '円グラフ', 'pie', `pie title \${1:Share}
    "\${2:A}" : \${3:60}
    "\${4:B}" : \${5:40}`],
  ['Mind map', 'マインドマップ', 'mindmap', `mindmap
    root((\${1:Topic}))
        \${2:Idea A}
            \${3:Detail}
        \${4:Idea B}`],
  ['Git graph', 'git グラフ', 'gitGraph', `gitGraph
    commit
    branch \${1:feature}
    checkout $1
    commit
    checkout main
    merge $1`],
  ['User journey', 'ユーザージャーニー', 'journey', `journey
    title \${1:My day}
    section \${2:Morning}
        \${3:Wake up}: \${4:3}: \${5:Me}`],
  ['Timeline', 'タイムライン', 'timeline', `timeline
    title \${1:History}
    \${2:2025} : \${3:Started}
    \${4:2026} : \${5:Released}`],
].map(([name, ja, prefix, body]) => ({ name, ja, prefix, body }))

export const mermaidDiagrams = DIAGRAMS

/** Built-in diagrams that no snippet of the user replaces by having the same name. */
function diagrams(user) {
  const names = new Set(user.map((s) => s.name))
  return DIAGRAMS.filter((d) => ![d.name, d.ja, 'Mermaid: ' + d.name, 'Mermaid: ' + d.ja].some((n) => names.has(n)))
}

/** Items for the / menu: { name, prefix, body }. */
export function slashSnippets(user, ja) {
  return [
    ...user.filter((s) => s.scopes.includes('markdown')).map((s) => ({ name: s.name, prefix: s.prefixes.join(' '), body: s.body })),
    ...diagrams(user).map((d) => ({ name: 'Mermaid: ' + (ja ? d.ja : d.name), prefix: d.prefix, body: '```mermaid\n' + d.body + '\n```\n$0' })),
  ]
}

/** Snippets for a code block: { prefix, detail, body }. `first`: at the first line of a block with nothing below it. */
export function fenceSnippets(user, lang, first, ja) {
  const out = []
  for (const s of user) {
    if (!lang || !s.scopes.includes(lang)) continue
    for (const prefix of s.prefixes) out.push({ prefix, detail: s.description || s.name, body: s.body })
  }
  if (lang === 'mermaid' && first) {
    for (const d of diagrams(user)) out.push({ prefix: d.prefix, detail: ja ? d.ja : d.name, body: d.body })
  }
  return out
}

// ---------- Mermaid keywords and symbols ----------
const KINDS = [
  [/^(flowchart|graph)\b/, {
    words: ['subgraph', 'end', 'direction', 'classDef', 'class', 'click', 'style', 'linkStyle', 'TD', 'LR', 'BT', 'RL'],
    symbols: ['-->', '---', '-.->', '==>', '--o', '--x', '<-->'],
  }],
  [/^sequenceDiagram\b/, {
    words: ['participant', 'actor', 'as', 'Note over', 'Note left of', 'Note right of', 'loop', 'alt', 'else', 'opt', 'par', 'and',
      'critical', 'break', 'rect', 'end', 'activate', 'deactivate', 'autonumber'],
    symbols: ['->>', '-->>', '->', '-->', '-x', '--x', '-)', '--)'],
    text: ':',
  }],
  [/^erDiagram\b/, {
    words: ['PK', 'FK', 'UK', 'string', 'int', 'float', 'boolean', 'date', 'datetime'],
    symbols: ['||--o{', '||--|{', '||--||', '}o--o{', '|o--o{', '}|..|{'],
    text: ':',
  }],
  [/^classDiagram\b/, {
    words: ['class', 'namespace', 'note'],
    symbols: ['<|--', '*--', 'o--', '-->', '..>', '..|>', '--', '<<interface>>', '<<abstract>>'],
    text: ':',
  }],
  [/^stateDiagram\b/, { words: ['state', 'note', 'end note', 'direction'], symbols: ['-->', '[*]'], text: ':' }],
  [/^gantt\b/, {
    words: ['title', 'dateFormat', 'axisFormat', 'section', 'excludes', 'done', 'active', 'crit', 'milestone', 'after'], symbols: [],
  }],
]

/** The diagram a block holds, from its lines above the cursor: undefined while it has no type yet, null when it has no list here. */
export function mermaidKind(lines) {
  let matter = false
  for (const line of lines) {
    const s = line.trim()
    if (s === '---') { matter = !matter; continue }
    if (matter || !s || s.startsWith('%%')) continue
    const kind = KINDS.find(([re]) => re.test(s))
    return kind ? kind[1] : null
  }
  return undefined
}

/** Keywords that go on from `typed`; none when it is a whole keyword already, so Return still starts a new line. */
export function mermaidWords(kind, typed) {
  return !kind || kind.words.includes(typed) ? [] : kind.words
}

/** Symbols that go on from the end of `before` (the line up to the cursor): { length, options } or null. */
export function mermaidSymbols(kind, before) {
  if (!kind) return null
  let length = 0
  for (const s of kind.symbols) {
    for (let n = s.length; n > length; n--) {
      if (before.endsWith(s.slice(0, n)) && !/[a-z]/i.test(s[0])) { length = n; break }
    }
  }
  if (!length) return null
  const typed = before.slice(-length), lead = before.slice(0, -length)
  if (/[-=.<>|{}*]$/.test(lead)) return null
  // At the start of a line these are something else, such as the } that ends an entity.
  if (!lead.trim() && !/^[[<]/.test(typed)) return null
  // Not inside a label or a message.
  if ((kind.text && lead.includes(kind.text)) || (lead.match(/"/g) || []).length % 2) return null
  if (!kind.text && ((lead.match(/[[({]/g) || []).length > (lead.match(/[\])}]/g) || []).length || (lead.match(/\|/g) || []).length % 2)) return null
  if (kind.symbols.includes(typed)) return null
  return { length, options: kind.symbols.filter((s) => s.startsWith(typed)) }
}
