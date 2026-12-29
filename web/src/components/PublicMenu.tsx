import { useEffect, useRef, useState } from 'react'

export type PublicMenuItem = { id: string; name: string; priceCents: number }
export type PublicMenuData = {
  businessId: string; businessName: string; businessType: string; recipes: PublicMenuItem[]
}
export type PublicCartQuote = {
  businessId: string; totalCents: number
  lines: { recipeId: string; name: string; quantity: number; unitPriceCents: number; lineTotalCents: number }[]
}
export type PublicMenuResponse = {
  ok: boolean; error?: string; menu?: PublicMenuData; cartQuote?: PublicCartQuote
}
const money = (cents: number) => '$' + (cents / 100).toFixed(2)

export function PublicMenu({ businessId, request }: {
  businessId: string
  request: (action: string, payload: Record<string, unknown>) => Promise<PublicMenuResponse>
}) {
  const [menu, setMenu] = useState<PublicMenuData | null>(null)
  const [status, setStatus] = useState<'loading' | 'ready' | 'error'>('loading')
  const [error, setError] = useState('')
  const [reload, setReload] = useState(0)
  const [quantities, setQuantities] = useState<Record<string, number>>({})
  const [cartQuote, setCartQuote] = useState<PublicCartQuote | null>(null)
  const [quoteStatus, setQuoteStatus] = useState<'idle' | 'loading' | 'error'>('idle')
  const [quoteError, setQuoteError] = useState('')
  const quoteGeneration = useRef(0)

  useEffect(() => {
    let active = true
    quoteGeneration.current += 1
    setStatus('loading'); setMenu(null); setError('')
    setQuantities({}); setCartQuote(null); setQuoteStatus('idle'); setQuoteError('')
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
    return () => { active = false; quoteGeneration.current += 1 }
  }, [businessId, request, reload])

  function quantityChanged(recipeId: string, value: number) {
    quoteGeneration.current += 1
    setQuantities(current => ({ ...current, [recipeId]: value }))
    setCartQuote(null); setQuoteStatus('idle'); setQuoteError('')
  }

  async function previewQuote() {
    if (!menu || quoteStatus === 'loading') return
    if (menu.recipes.some(item => {
      const quantity = quantities[item.id] ?? 0
      return !Number.isSafeInteger(quantity) || quantity < 0 || quantity > 20
    })) {
      setQuoteError('Each quantity must be a whole number between 0 and 20.')
      setQuoteStatus('error')
      return
    }
    const items = menu.recipes.filter(item => (quantities[item.id] ?? 0) > 0)
      .map(item => ({ recipeId: item.id, quantity: quantities[item.id] }))
    if (items.length === 0 || items.length > 16) {
      setQuoteError('Choose between 1 and 16 different recipes to preview.')
      setQuoteStatus('error')
      return
    }
    const generation = ++quoteGeneration.current
    setQuoteStatus('loading'); setQuoteError(''); setCartQuote(null)
    try {
      const result = await request('getPublicQuote', { businessId, items })
      if (generation !== quoteGeneration.current) return
      if (!result.ok || !result.cartQuote) {
        setQuoteError(result.error === 'not_found'
          ? 'One or more recipes changed. Reload the menu before retrying.'
          : result.error || 'Could not calculate this preview.')
        setQuoteStatus('error')
        return
      }
      setCartQuote(result.cartQuote)
      setQuoteStatus('idle')
    } catch (error) {
      if (generation !== quoteGeneration.current) return
      setQuoteError(error instanceof Error ? error.message : 'Could not calculate this preview.')
      setQuoteStatus('error')
    }
  }

  return <section aria-label="Customer menu" className="flex-1 min-h-0 overflow-auto p-6 sm:p-10">
    {status === 'loading' && <p role="status">Loading menu…</p>}
    {status === 'error' && <p role="alert">{error}</p>}
    {status === 'ready' && menu && <>
      <p className="text-sm tracking-widest uppercase text-muted">{menu.businessType}</p>
      <h2 className="mt-1 text-3xl">{menu.businessName}</h2>
      <p className="text-muted">Browse recipes and preview a server-priced basket. This is not an order: payment, checkout, stock availability and collection are not yet supported.</p>
      {menu.recipes.length === 0 ? <p>No menu items are configured yet.</p>
        : <>
          <ul className="grid gap-3 mt-6 p-0 max-w-[760px]">
            {menu.recipes.map(item => <li key={item.id} className="list-none rounded-lg border border-solid border-border bg-raised p-4 flex items-center justify-between gap-4">
              <div className="flex-1 min-w-0"><strong>{item.name}</strong>
                <p className="my-1 text-muted tabular-nums">{money(item.priceCents)}</p></div>
              <label className="grid gap-1 text-sm" htmlFor={'qty-' + item.id}>Quantity
                <input id={'qty-' + item.id} type="number" min="0" max="20" step="1"
                  aria-label={'Quantity for ' + item.name}
                  className="w-20 rounded-lg border border-solid border-border bg-control px-2 py-1 text-right"
                  value={quantities[item.id] ?? 0}
                  onChange={event => quantityChanged(item.id, Number(event.target.value))}/>
              </label>
            </li>)}
          </ul>
          {menu.recipes.length === 100 && <p className="text-muted">Showing the first 100 recipes.</p>}
          <button type="button" disabled={quoteStatus === 'loading'}
            onClick={() => void previewQuote()}
            className="mt-5 rounded-lg bg-accent border border-solid border-border px-4 py-2">
            {quoteStatus === 'loading' ? 'Calculating…' : 'Preview basket total'}
          </button>
        </>}
      {quoteStatus === 'error' && <p role="alert">{quoteError}</p>}
      {cartQuote && <section className="mt-6 max-w-[760px] rounded-lg border border-solid border-border bg-raised p-4"
        aria-label="Price preview" aria-live="polite">
        <h3 className="mt-0">Price preview — not an order</h3>
        <ul className="p-0">
          {cartQuote.lines.map(line => <li key={line.recipeId} className="flex justify-between gap-3 py-1">
            <span>{line.quantity} × {line.name}</span>
            <span className="tabular-nums">{money(line.lineTotalCents)}</span>
          </li>)}
        </ul>
        <p className="text-lg font-bold">Total: {money(cartQuote.totalCents)}</p>
        <p className="text-muted">Prices may change. Nothing has been charged or reserved.</p>
      </section>}
    </>}
    <button type="button" onClick={() => setReload(current => current + 1)} disabled={status === 'loading'}
      className="mt-5 rounded-lg bg-control border border-solid border-border px-4 py-2">Reload menu</button>
  </section>
}
