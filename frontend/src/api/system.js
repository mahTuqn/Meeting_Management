async function request(path, signal) {
  const response = await fetch('/api/v1/' + path, {
    headers: { Accept: 'application/json' },
    cache: 'no-store',
    signal,
  })
  if (!response.headers.get('content-type')?.includes('application/json')) {
    throw new Error('Không nhận được phản hồi JSON từ Laravel.')
  }
  return { ok: response.ok, body: await response.json() }
}

export async function inspectSystem(signal) {
  const health = await request('health', signal)
  if (health.body.database === 'unavailable') {
    return { database: false, tables: null, message: 'Laravel đang chạy. Kiểm tra dịch vụ MySQL và cấu hình kết nối.' }
  }
  if (!health.ok || health.body.database !== 'connected') {
    throw new Error('Không xác định được trạng thái API.')
  }

  const schema = await request('schema', signal)
  if (!schema.ok || !Array.isArray(schema.body.data)) {
    return { database: true, tables: null, message: 'Không đọc được lược đồ. Kiểm tra quyền MySQL và APP_ENV=local.' }
  }
  return { database: true, tables: schema.body.data }
}
