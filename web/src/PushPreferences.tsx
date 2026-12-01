import { useEffect, useState } from 'react'
import {
  deleteWebPushSubscription,
  getWebPushConfig,
  getWebPushSubscriptions,
  saveWebPushSubscription,
  type WebPushConfig,
  type WebPushSubscriptionRecord,
} from './api'

function decodeApplicationServerKey(value: string) {
  const normalized = value.replace(/-/g, '+').replace(/_/g, '/')
  const padded = normalized.padEnd(normalized.length + ((4 - normalized.length % 4) % 4), '=')
  const decoded = window.atob(padded)
  const bytes = new Uint8Array(decoded.length)
  for (let index = 0; index < decoded.length; index += 1) bytes[index] = decoded.charCodeAt(index)
  return bytes
}

export default function PushPreferences() {
  const [config, setConfig] = useState<WebPushConfig | null>(null)
  const [record, setRecord] = useState<WebPushSubscriptionRecord | null>(null)
  const [supported, setSupported] = useState(false)
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState('')

  useEffect(() => {
    const canUsePush = window.isSecureContext && 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window
    setSupported(canUsePush)
    let active = true
    const browserSubscription = canUsePush
      ? navigator.serviceWorker.register('/service-worker.js').then((registration) => registration.pushManager.getSubscription()).catch(() => null)
      : Promise.resolve(null)
    Promise.all([
      getWebPushConfig(),
      getWebPushSubscriptions(),
      browserSubscription,
    ]).then(async ([pushConfig, subscriptions, browserSubscription]) => {
      if (!active) return
      setConfig(pushConfig)
      if (!browserSubscription) { setRecord(null); return }
      const digest = await window.crypto.subtle.digest('SHA-256', new TextEncoder().encode(browserSubscription.endpoint))
      const fingerprint = Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, '0')).join('')
      if (active) setRecord(subscriptions.find((item) => item.endpoint_fingerprint === fingerprint) ?? null)
    }).catch(() => { if (active) setMessage('Unable to check push notification settings.') })
    return () => { active = false }
  }, [])

  async function enable() {
    setBusy(true); setMessage('')
    try {
      if (!supported) throw new Error('Push notifications need a supported browser and a secure connection (HTTPS or localhost).')
      const permission = await Notification.requestPermission()
      if (permission !== 'granted') throw new Error('Allow notifications in your browser to enable push reminders.')
      const pushConfig = config ?? await getWebPushConfig()
      setConfig(pushConfig)
      if (!pushConfig.enabled || !pushConfig.public_key) throw new Error('The server has not configured web push keys yet.')
      const registration = await navigator.serviceWorker.register('/service-worker.js')
      await navigator.serviceWorker.ready
      const subscription = await registration.pushManager.subscribe({
        userVisibleOnly: true,
        applicationServerKey: decodeApplicationServerKey(pushConfig.public_key),
      })
      const payload = subscription.toJSON()
      if (!subscription.endpoint || !payload.keys?.p256dh || !payload.keys.auth) throw new Error('Your browser did not return a complete push subscription.')
      const saved = await saveWebPushSubscription({ endpoint: subscription.endpoint, keys: { p256dh: payload.keys.p256dh, auth: payload.keys.auth } })
      setRecord(saved)
      setMessage('Push reminders are enabled for this browser.')
    } catch (cause) {
      setMessage(cause instanceof Error ? cause.message : 'Unable to enable push notifications.')
    } finally { setBusy(false) }
  }

  async function disable() {
    setBusy(true); setMessage('')
    try {
      if (record) await deleteWebPushSubscription(record.id)
      const registration = await navigator.serviceWorker.getRegistration('/service-worker.js')
      const subscription = await registration?.pushManager.getSubscription()
      await subscription?.unsubscribe()
      setRecord(null)
      setMessage('Push reminders are disabled for this browser.')
    } catch (cause) {
      setMessage(cause instanceof Error ? cause.message : 'Unable to disable push notifications.')
    } finally { setBusy(false) }
  }

  return <div className="push-preferences">
    <div><strong>Browser push reminders</strong><p>{record ? 'This browser is subscribed to journey reminders.' : config?.enabled ? 'Get a browser notification when a journey reminder is due.' : 'Push delivery needs VAPID keys configured on the server.'}</p></div>
    {record ? <button type="button" className="outline-button" disabled={busy} onClick={() => void disable()}>{busy ? 'Updating…' : 'Turn off'}</button> : <button type="button" className="outline-button" disabled={busy || !supported || !config?.enabled} onClick={() => void enable()}>{busy ? 'Updating…' : 'Enable push'}</button>}
    {message && <p className="push-preferences-message" role="status">{message}</p>}
  </div>
}
