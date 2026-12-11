import { useCallback, useEffect, useState } from 'react'
import { createOrder, fetchInfo, fetchOrders } from './api.js'

const EMPTY = { customerId: '', product: '', amount: '' }

export default function App() {
  const [info, setInfo] = useState(null)
  const [orders, setOrders] = useState([])
  const [form, setForm] = useState(EMPTY)
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(false)

  const load = useCallback(async () => {
    try {
      setError('')
      const [i, o] = await Promise.all([fetchInfo(), fetchOrders()])
      setInfo(i)
      setOrders(o)
    } catch (e) {
      setError(e.message)
    }
  }, [])

  useEffect(() => {
    load()
  }, [load])

  async function onSubmit(e) {
    e.preventDefault()
    if (!form.customerId || !form.product || !form.amount) return
    setLoading(true)
    setError('')
    try {
      const created = await createOrder({
        customerId: form.customerId,
        product: form.product,
        amount: Number(form.amount),
      })
      setForm(EMPTY)
      // Give the Kafka consumer a beat to mark it PROCESSED, then reload.
      await new Promise((r) => setTimeout(r, 1500))
      await load()
      // ensure the newly created order is visible even if reload raced
      setOrders((prev) => (prev.some((o) => o.id === created.id) ? prev : [created, ...prev]))
    } catch (err) {
      setError(err.message)
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="container">
      <header>
        <h1>Order Service</h1>
        {info && (
          <p className="info">
            {info.message} — <code>{info.service}</code>
          </p>
        )}
      </header>

      {error && <div className="error">⚠ {error}</div>}

      <section>
        <h2>Create order</h2>
        <form onSubmit={onSubmit} className="form">
          <input
            placeholder="Customer ID"
            value={form.customerId}
            onChange={(e) => setForm({ ...form, customerId: e.target.value })}
          />
          <input
            placeholder="Product"
            value={form.product}
            onChange={(e) => setForm({ ...form, product: e.target.value })}
          />
          <input
            placeholder="Amount"
            type="number"
            step="0.01"
            value={form.amount}
            onChange={(e) => setForm({ ...form, amount: e.target.value })}
          />
          <button type="submit" disabled={loading}>
            {loading ? 'Submitting…' : 'Create'}
          </button>
        </form>
      </section>

      <section>
        <div className="section-head">
          <h2>Orders</h2>
          <button onClick={load}>Refresh</button>
        </div>
        <table>
          <thead>
            <tr>
              <th>ID</th>
              <th>Customer</th>
              <th>Product</th>
              <th>Amount</th>
              <th>Status</th>
            </tr>
          </thead>
          <tbody>
            {orders.length === 0 ? (
              <tr>
                <td colSpan={5} className="empty">
                  No orders yet.
                </td>
              </tr>
            ) : (
              orders.map((o) => (
                <tr key={o.id}>
                  <td className="mono">{o.id.slice(0, 8)}…</td>
                  <td>{o.customerId}</td>
                  <td>{o.product}</td>
                  <td>{o.amount}</td>
                  <td>
                    <span className={`status ${o.status.toLowerCase()}`}>{o.status}</span>
                  </td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </section>
    </div>
  )
}
