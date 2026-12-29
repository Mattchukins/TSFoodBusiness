import { useEffect, useState } from 'react'

export type PublicMenuItem = { id: string; name: string; priceCents: number }
export type PublicMenuData = {
  businessId: string; businessName: string; businessType: string; recipes: PublicMenuItem[]
}
export type PublicMenuResponse = { ok: boolean; error?: string; menu?: PublicMenuData }

export function PublicMenu({ businessId, request }: {
  businessId: string
  request: (action: string, payload: Record<string, unknown>) => Promise<PublicMenuResponse>
}) {
  const [menu, setMenu] = useState<PublicMenuData | null>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'error'>('loading')
  const [error, setError] = useState('')
  const [reload, setReload] = useState(0)
  useEffect(() => {
    let active = true
    setStatus('loading'); setMenu(null); setError('')
    void request('getPublicMenu', { businessId }).then(response => {
      if (!active) return
      if (!response.ok || !response.menu) {
        setStatus('error')
        setError(response.error === 'menus_disabled' ? 'Menu browsing is not enabled on this server.'
          : response.error === 'not_found' ? 'This business could not be found.'
            : response.error || 'Could not load this menu.')
        return
      }
      setMenu(response.menu)
      setStatus('ready')
    }).catch(error => {
      if (!active) return
      setStatus('error')
      setError(error instanceof Error ? error.message : 'Could not load this menu.')
    })
    return () => { active = false }
  }, [businessId, request, reload])

  return <section aria-label="Customer menu" className="flex-1 min-h-0 overflow-auto p-6 sm:p-10">
    {status === 'loading' && <p role="status">Loading menu…</p>}
    {status === 'error' && <p role="alert">{error}</p>}
    {status === 'ready' && menu && <>
      <p className="text-sm tracking-widest uppercase text-muted">{menu.businessType}</p>
      <h2 className="mt-1 text-3xl">{menu.businessName}</h2>
      <p className="text-muted">Browse the saved recipe catalogue. Ordering, payment and stock availability are not yet supported.</p>
      {menu.recipes.length === 0 ? <p>No menu items are configured yet.</p>
        : <ul className="grid gap-3 mt-6 p-0 max-w-[760px]">
          {menu.recipes.map(item => <li key={item.id} className="list-none rounded-lg border border-solid border-border bg-raised p-4 flex items-center justify-between gap-4">
            <span className="font-semibold">{item.name}</span>
            <span aria-label={item.priceCents + ' cents'} className="tabular-nums whitespace-nowrap">
              {'$' + (item.priceCents / 100).toFixed(2)}
            </span>
          </li>)}
        </ul>}
      {menu.recipes.length === 100 && <p className="text-muted">Showing the first 100 items.</p>}
    </>}
    <button type="button" onClick={() => setReload(current => current + 1)} disabled={status === 'loading'}
      className="mt-5 rounded-lg bg-control border border-solid border-border px-4 py-2">Reload menu</button>
  </section>
}
