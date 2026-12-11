// All backend calls use a same-origin relative path. In the cluster, the nginx
// pod reverse-proxies /api/* to the order-service Service (pod-to-pod).
const BASE = '/api'

export async function fetchInfo() {
  const res = await fetch(`${BASE}/info`)
  if (!res.ok) throw new Error(`GET /info failed: ${res.status}`)
  return res.json()
}

export async function fetchOrders() {
  const res = await fetch(`${BASE}/orders`)
  if (!res.ok) throw new Error(`GET /orders failed: ${res.status}`)
  return res.json()
}

export async function createOrder({ customerId, product, amount }) {
  const res = await fetch(`${BASE}/orders`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ customerId, product, amount }),
  })
  if (!res.ok) throw new Error(`POST /orders failed: ${res.status}`)
  return res.json()
}
