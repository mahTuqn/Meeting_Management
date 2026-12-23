import { useEffect, useState } from 'react'
import { CalendarDays, CircleCheck, CircleDashed, CircleAlert, RefreshCw, Search } from 'lucide-react'
import { inspectSystem } from './api/system.js'
import { summarize, tableStatus } from './schema.js'

const states = {
  missing: ['Chưa tạo', CircleDashed],
  different: ['Cần kiểm tra', CircleAlert],
  matched: ['Khớp số lượng', CircleCheck],
}

function Schema({ tables }) {
  const [query, setQuery] = useState('')
  const [filter, setFilter] = useState('all')
  const summary = summarize(tables)
  const rows = tables.filter(row =>
    (filter === 'all' || tableStatus(row) === filter) &&
    (row.name + ' ' + row.table).toLowerCase().includes(query.toLowerCase().trim()),
  )
  const stats = [
    ['Bảng đã tạo', summary.created, tables.length],
    ['Cột dữ liệu', summary.columns, summary.expected.columns],
    ['Khóa ngoại', summary.foreign_keys, summary.expected.foreign_keys],
  ]
  return (
    <>
      <section className="stats" aria-label="Số lượng thực tế và dự kiến">
        {stats.map(([title, value, total]) => (
          <div key={title}>
            <span>{title}</span>
            <strong>{value} <small>/ {total}</small></strong>
            <progress max={total || 1} value={value} aria-label={title} />
          </div>
        ))}
      </section>
      <section className="panel">
        <div className="toolbar">
          <h2>Danh sách bảng</h2>
          <label><Search size={17} /><input type="search" value={query} aria-label="Tìm bảng"
            onChange={e => setQuery(e.target.value)} placeholder="Tìm tên bảng…" /></label>
          <select aria-label="Lọc trạng thái" value={filter} onChange={e => setFilter(e.target.value)}>
            <option value="all">Tất cả trạng thái</option>
            {Object.entries(states).map(([key, [name]]) => <option key={key} value={key}>{name}</option>)}
          </select>
        </div>
        <div className="scroll">
          <table>
            <thead><tr><th>Tên bảng</th><th>Số cột</th><th>Khóa ngoại</th><th>Trạng thái</th></tr></thead>
            <tbody>
              {rows.map(row => {
                const status = tableStatus(row)
                const [label, Icon] = states[status]
                return (
                  <tr key={row.table}>
                    <td>{row.name}<code>{row.table}</code></td>
                    <td>{row.actual?.columns ?? '—'} / {row.expected.columns}</td>
                    <td>{row.actual?.foreign_keys ?? '—'} / {row.expected.foreign_keys}</td>
                    <td><span className={'tag ' + status}><Icon size={15} />{label}</span></td>
                  </tr>
                )
              })}
              {!rows.length && <tr><td colSpan={4}>Không tìm thấy bảng phù hợp.</td></tr>}
            </tbody>
          </table>
        </div>
      </section>
      <p>Số liệu hiển thị theo thứ tự thực tế / dự kiến. Cần kiểm tra riêng tên cột, kiểu dữ liệu và ràng buộc trong MySQL Workbench.</p>
    </>
  )
}

export default function App() {
  const [attempt, setAttempt] = useState(0)
  const [state, setState] = useState(null)

  useEffect(() => {
    const controller = new AbortController()
    const signal = AbortSignal.any([controller.signal, AbortSignal.timeout(10000)])
    inspectSystem(signal)
      .then(result => { if (!controller.signal.aborted) setState(result) })
      .catch(() => {
        if (!controller.signal.aborted) setState({ message: 'Không tải được kết quả. Kiểm tra dịch vụ backend và thử lại.' })
      })
    return () => controller.abort()
  }, [attempt])

  const connected = state?.database
  return (
    <>
      <header><div className="wrap bar"><CalendarDays size={24} />Meeting Management <span>Nhóm 2</span></div></header>
      <main className="wrap">
        <section className="intro">
          <div>
            <div className="eyebrow">Sprint 1 · Môi trường phát triển</div>
            <h1>Kiểm tra cơ sở dữ liệu</h1>
            <p>Đối chiếu cấu trúc MySQL với từ điển dữ liệu của nhóm.</p>
          </div>
          <button disabled={!state} onClick={() => { setState(null); setAttempt(n => n + 1) }}>
            <RefreshCw size={17} />{state ? 'Kiểm tra lại' : 'Đang kiểm tra…'}
          </button>
        </section>
        <div className="connections" role="status">
          <span className={connected !== undefined ? 'online' : ''}>Laravel API · {connected !== undefined ? 'Đã kết nối' : 'Chưa xác định'}</span>
          <span className={connected ? 'online' : ''}>MySQL · {connected ? 'Đã kết nối' : connected === false ? 'Mất kết nối' : 'Chưa xác định'}</span>
        </div>
        {state?.message && <p role="alert">{state.message}</p>}
        {state?.tables && <Schema tables={state.tables} />}
      </main>
    </>
  )
}
