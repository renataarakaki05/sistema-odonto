import { useEffect, useState } from 'react'

/** La hora actual, renovada cada minuto: la agenda queda abierta todo el día en recepción. */
export function useAhora(): Date {
  const [ahora, setAhora] = useState(() => new Date())
  useEffect(() => {
    const intervalo = setInterval(() => setAhora(new Date()), 60_000)
    return () => clearInterval(intervalo)
  }, [])
  return ahora
}
