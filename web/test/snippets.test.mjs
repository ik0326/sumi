import test from 'node:test'
import assert from 'node:assert/strict'
import { toTemplate, slashSnippets, fenceSnippets, mermaidKind, mermaidWords, mermaidSymbols, mermaidDiagrams } from '../src/snippets.js'

const now = new Date(2026, 0, 5, 7, 8, 9)
const t = (s) => toTemplate(s, now)

test('tab stops, and the end of the text as the last one', () => {
  assert.equal(t('a $1 b'), 'a ${1} b${0}')
  assert.equal(t('## ${1:Topic}\n$0'), '## ${1:Topic}\n${0}')
  assert.equal(t('plain'), 'plain')
})
test('a repeated stop takes the same text', () => {
  assert.equal(t('$1 ${1:API} ${1}$0'), '${1:API} ${1:API} ${1:API}${0}')
})
test('a choice starts as its first value', () => {
  assert.equal(t('${1|a\\,b,c|}$0'), '${1:a,b}${0}')
})
test('variables', () => {
  assert.equal(t('$CURRENT_YEAR-${CURRENT_MONTH}-$CURRENT_DATE $CURRENT_YEAR_SHORT $CURRENT_HOUR:$CURRENT_MINUTE:$CURRENT_SECOND'),
    '2026-01-05 26 07:08:09')
  assert.equal(t('$1 $TM_FILENAME$0'), '${1} ${2:TM_FILENAME}${0}')
  assert.equal(t('${1:$CURRENT_YEAR}$0'), '${1:2026}${0}')
})
test('escapes, braces and plain dollars', () => {
  assert.equal(t('\\$1 \\} \\\\ a{b} #{c} $ 5'), '$1 \\} \\ a\\{b\\} #\\{c\\} $ 5')
})
test('nested fields and defaults with braces become text', () => {
  assert.equal(t('${1:a ${2:b}}$0'), '${1:a b}${0}')
  assert.equal(t('${1:{x\\}}$0'), '\\{x\\}${1}${0}')
  assert.equal(t('${1:$1}$0'), '${1}${0}')
})

const user = [
  { name: 'Meeting', prefixes: ['mtg', 'meet'], body: 'x', description: '', scopes: ['markdown'] },
  { name: 'API', prefixes: ['api'], body: 'y', description: 'Calls', scopes: ['mermaid', 'python'] },
  { name: 'ER diagram', prefixes: ['er'], body: 'z', description: '', scopes: ['mermaid'] },
]
test('where snippets show', () => {
  const slash = slashSnippets(user, false)
  assert.deepEqual(slash[0], { name: 'Meeting', prefix: 'mtg meet', body: 'x' })
  assert.equal(slash.length, 1 + 10)
  assert.ok(!slash.some((s) => s.name === 'Mermaid: ER diagram'))
  assert.ok(slashSnippets([], true).some((s) => s.name === 'Mermaid: ER 図'))
  assert.deepEqual(fenceSnippets(user, 'python', true, false), [{ prefix: 'api', detail: 'Calls', body: 'y' }])
  assert.equal(fenceSnippets(user, 'mermaid', false, false).length, 2)
  assert.equal(fenceSnippets(user, 'mermaid', true, false).length, 12)
  assert.deepEqual(fenceSnippets(user, '', true, false), [])
})

test('the kind of a diagram', () => {
  assert.equal(mermaidKind(['', '%% note']), undefined)
  assert.equal(mermaidKind(['pie title x']), null)
  assert.ok(mermaidKind(['---', 'title: x', '---', 'erDiagram']).words.includes('PK'))
  for (const d of mermaidDiagrams) assert.notEqual(mermaidKind(d.body.split('\n')), undefined)
})
test('keywords stop once one is complete', () => {
  const flow = mermaidKind(['graph TD'])
  assert.ok(mermaidWords(flow, 'su').includes('subgraph'))
  assert.deepEqual(mermaidWords(flow, 'end'), [])
})
test('symbols', () => {
  const er = mermaidKind(['erDiagram']), flow = mermaidKind(['flowchart TD']), seq = mermaidKind(['sequenceDiagram'])
  const cls = mermaidKind(['classDiagram']), state = mermaidKind(['stateDiagram-v2'])
  assert.deepEqual(mermaidSymbols(er, '  USER |'), { length: 1, options: ['||--o{', '||--|{', '||--||', '|o--o{'] })
  assert.deepEqual(mermaidSymbols(er, '  USER ||--'), { length: 4, options: ['||--o{', '||--|{', '||--||'] })
  assert.equal(mermaidSymbols(er, '  }'), null)
  assert.equal(mermaidSymbols(er, 'A ||--o{ B : x-'), null)
  assert.equal(mermaidSymbols(er, 'A ||--o{'), null)
  assert.ok(mermaidSymbols(flow, 'A-').options.includes('-.->'))
  assert.equal(mermaidSymbols(flow, 'A[pre-'), null)
  assert.equal(mermaidSymbols(flow, 'A -->'), null)
  assert.ok(mermaidSymbols(flow, 'A[x] -->|yes| B -').options.includes('-->'))
  assert.equal(mermaidSymbols(seq, 'A->>B: re-'), null)
  assert.deepEqual(mermaidSymbols(seq, 'A-').options.length, 8)
  assert.equal(mermaidSymbols(cls, '    -'), null)
  assert.deepEqual(mermaidSymbols(cls, '    <').options, ['<|--', '<<interface>>', '<<abstract>>'])
  assert.deepEqual(mermaidSymbols(state, '    [').options, ['[*]'])
  assert.equal(mermaidSymbols(null, 'A -'), null)
})
