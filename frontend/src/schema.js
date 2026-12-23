export function tableStatus({ actual, expected }) {
  if (!actual) return 'missing'
  if (actual.columns !== expected.columns || actual.foreign_keys !== expected.foreign_keys) return 'different'
  return 'matched'
}

export function summarize(tables) {
  return tables.reduce((result, table) => {
    if (table.actual) result.created++
    for (const key of ['columns', 'foreign_keys']) {
      result[key] += table.actual?.[key] ?? 0
      result.expected[key] += table.expected[key]
    }
    return result
  }, { created: 0, columns: 0, foreign_keys: 0, expected: { columns: 0, foreign_keys: 0 } })
}
