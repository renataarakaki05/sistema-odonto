import type { ReactNode } from 'react'

/** Etiqueta con su control y, debajo, el error de ese campo que devolvió la API. */
export function Campo({ etiqueta, error, children }: { etiqueta: string; error?: string; children: ReactNode }) {
  return (
    <label>
      {etiqueta}
      {children}
      {error && <span className="error campo-error">{error}</span>}
    </label>
  )
}
