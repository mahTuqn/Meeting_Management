import test from 'node:test'
import assert from 'node:assert/strict'
import { summarize, tableStatus } from '../src/schema.js'

const expected = { columns: 7, foreign_keys: 0 }

test('phân biệt chưa tạo, số lượng khác và số lượng khớp', () => {
  assert.equal(tableStatus({ actual: null, expected }), 'missing')
  assert.equal(tableStatus({ actual: { columns: 7, foreign_keys: 1 }, expected }), 'different')
  assert.equal(tableStatus({ actual: { columns: 8, foreign_keys: 0 }, expected }), 'different')
  assert.equal(tableStatus({ actual: { ...expected }, expected }), 'matched')
})

test('bảng chưa tạo chỉ được cộng vào dự kiến', () => {
  const tables = [{ expected, actual: null }, { expected, actual: { columns: 6, foreign_keys: 1 } }]
  assert.deepEqual(summarize(tables), {
    created: 1, columns: 6, foreign_keys: 1, expected: { columns: 14, foreign_keys: 0 },
  })
})
