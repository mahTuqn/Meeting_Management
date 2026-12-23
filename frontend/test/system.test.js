import { test } from 'node:test'
import assert from 'node:assert/strict'
import { inspectSystem } from '../src/api/system.js'

test('đọc được kết quả khi MySQL chưa có bảng nghiệp vụ', async t => {
  const calls = []
  t.mock.method(globalThis, 'fetch', async path => {
    calls.push(path)
    return Response.json(path.endsWith('health')
      ? { status: 'ok', database: 'connected' }
      : { data: [{ table: 'users', actual: null }] })
  })
  const result = await inspectSystem()
  assert.deepEqual(calls, ['/api/v1/health', '/api/v1/schema'])
  assert.equal(result.database, true)
  assert.equal(result.tables[0].actual, null)
})

test('dừng sau health nếu MySQL mất kết nối', async t => {
  const mock = t.mock.method(globalThis, 'fetch', async () =>
    Response.json({ status: 'degraded', database: 'unavailable' }, { status: 503 }))
  const result = await inspectSystem()
  assert.equal(result.database, false)
  assert.equal(result.tables, null)
  assert.equal(mock.mock.callCount(), 1)
})

test('phản hồi HTML từ proxy không được tính là kết nối thành công', async t => {
  t.mock.method(globalThis, 'fetch', async () => new Response('<html></html>'))
  await assert.rejects(inspectSystem(), /JSON/)
})
