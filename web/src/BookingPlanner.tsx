import { useEffect, useState } from 'react'
import {
  createBookingPlan,
  createBookingReminder,
  deleteBookingPlan,
  getBookingPlans,
  getNotifications,
  updateBookingPlan,
  type BookingPlan,
  type NotificationLog,
  type Station,
} from './api'
import PushPreferences from './PushPreferences'

function localInputDateTime(date = new Date()) {
  const local = new Date(date.getTime() - date.getTimezoneOffset() * 60_000)
  return local.toISOString().slice(0, 16)
}

function displayDate(value: string) {
  return new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(value))
}

export default function BookingPlanner({
  signedIn,
  source,
  destination,
  journeyDate,
  onRequireSignIn,
}: {
  signedIn: boolean
  source: Station | null
  destination: Station | null
  journeyDate: string
  onRequireSignIn: () => void
}) {
  const [plans, setPlans] = useState<BookingPlan[]>([])
  const [notifications, setNotifications] = useState<NotificationLog[]>([])
  const [label, setLabel] = useState('')
  const [travelClass, setTravelClass] = useState('SL')
  const [quota, setQuota] = useState('GN')
  const [reminderTimes, setReminderTimes] = useState<Record<number, string>>({})
  const [loading, setLoading] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const [message, setMessage] = useState('')

  async function refresh() {
    if (!signedIn) { setPlans([]); setNotifications([]); return }
    setLoading(true)
    try {
      const [nextPlans, nextNotifications] = await Promise.all([getBookingPlans(), getNotifications()])
      setPlans(nextPlans)
      setNotifications(nextNotifications)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Unable to load booking plans.')
    } finally { setLoading(false) }
  }

  useEffect(() => { void refresh() }, [signedIn])

  async function addPlan() {
    if (!source || !destination) { setError('Choose both stations in Find your train first.'); return }
    setBusy(true); setError(''); setMessage('')
    try {
      const plan = await createBookingPlan({
        source_code: source.code,
        destination_code: destination.code,
        journey_date: journeyDate,
        preferred_class: travelClass,
        quota,
        label: label.trim(),
      })
      setPlans((items) => [...items, plan].sort((a, b) => a.journey_date.localeCompare(b.journey_date)))
      setLabel('')
      setMessage(`${source.code} → ${destination.code} added to your booking plans.`)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Unable to create this plan.')
    } finally { setBusy(false) }
  }

  async function addReminder(plan: BookingPlan) {
    const value = reminderTimes[plan.id] || localInputDateTime(new Date(Date.now() + 60 * 60 * 1000))
    setBusy(true); setError(''); setMessage('')
    try {
      const reminder = await createBookingReminder(plan.id, new Date(value).toISOString())
      setPlans((items) => items.map((item) => item.id === plan.id ? { ...item, reminders: [...item.reminders, reminder].sort((a, b) => a.remind_at.localeCompare(b.remind_at)) } : item))
      setMessage('Reminder scheduled. Delivery uses the account email configured on the server.')
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Unable to schedule this reminder.')
    } finally { setBusy(false) }
  }

  async function changeStatus(plan: BookingPlan, status: BookingPlan['status']) {
    setBusy(true); setError(''); setMessage('')
    try {
      const updated = await updateBookingPlan(plan.id, status)
      setPlans((items) => items.map((item) => item.id === plan.id ? updated : item))
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Unable to update this plan.')
    } finally { setBusy(false) }
  }

  async function removePlan(plan: BookingPlan) {
    setBusy(true); setError(''); setMessage('')
    try {
      await deleteBookingPlan(plan.id)
      setPlans((items) => items.filter((item) => item.id !== plan.id))
      setMessage('Booking plan removed.')
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Unable to remove this plan.')
    } finally { setBusy(false) }
  }

  return <section className="planner-section" id="plans" aria-labelledby="plans-title">
    <div className="section-heading">
      <div><p className="eyebrow">BOOK WHEN YOU’RE READY</p><h2 id="plans-title">Booking plans & reminders</h2></div>
      <span className="saved-count">{signedIn ? `${plans.length} plans` : 'Plan ahead'}</span>
    </div>
    {!signedIn ? <div className="saved-empty">
      <span className="saved-icon">◷</span><div><strong>Make booking day easier</strong><p>Save a journey plan and schedule an email reminder. Booking always stays in your hands.</p></div>
      <button type="button" onClick={onRequireSignIn}>Sign in to plan <span>↗</span></button>
    </div> : <>
      <div className="plan-create">
        <div className="plan-create-copy"><strong>Create a booking plan</strong><p>{source && destination ? `${source.name} (${source.code}) → ${destination.name} (${destination.code}) · ${journeyDate}` : 'Choose your stations in Find your train, then create a plan here.'}</p></div>
        <div className="plan-fields">
          <label className="plan-label">Plan name<input value={label} maxLength={80} placeholder="Optional, e.g. Weekend visit" onChange={(event) => setLabel(event.target.value)} /></label>
          <label className="plan-label">Class<select value={travelClass} onChange={(event) => setTravelClass(event.target.value)}>{['SL', '3A', '2A', '1A', 'CC', 'EC', '2S'].map((item) => <option key={item}>{item}</option>)}</select></label>
          <label className="plan-label">Quota<select value={quota} onChange={(event) => setQuota(event.target.value)}>{['GN', 'TQ', 'LD', 'SS'].map((item) => <option key={item}>{item}</option>)}</select></label>
          <button className="search-button plan-create-button" type="button" disabled={busy || !source || !destination} onClick={() => void addPlan()}>{busy ? 'Saving…' : 'Create plan'} <span aria-hidden="true">＋</span></button>
        </div>
      </div>
      {error && <p className="form-error search-feedback" role="alert">{error}</p>}
      {message && <p className="success-feedback" role="status">{message}</p>}
      {loading ? <div className="empty-results">Loading your plans…</div> : plans.length ? <div className="plan-list">
        {plans.map((plan) => <article className="plan-card" key={plan.id}>
          <div className="plan-card-head"><div><span className={`plan-status ${plan.status}`}>{plan.status}</span><h3>{plan.label || `${plan.source_station.city} to ${plan.destination_station.city}`}</h3><p>{plan.source_station.code} → {plan.destination_station.code} · {plan.journey_date} · {plan.preferred_class} / {plan.quota}</p></div><a className="handoff-link" href={plan.booking_handoff_url} target="_blank" rel="noreferrer">Open official booking site ↗</a></div>
          {plan.status === 'planned' && <div className="plan-reminder-control"><label className="plan-label">Email reminder<input type="datetime-local" min={localInputDateTime()} value={reminderTimes[plan.id] ?? ''} onChange={(event) => setReminderTimes((times) => ({ ...times, [plan.id]: event.target.value }))} /></label><button type="button" className="outline-button" disabled={busy} onClick={() => void addReminder(plan)}>Schedule reminder</button></div>}
          {plan.reminders.length > 0 && <ul className="reminder-list">{plan.reminders.map((reminder) => <li key={reminder.id}><span>{displayDate(reminder.remind_at)}</span><span className={`reminder-status ${reminder.status}`}>{reminder.status}</span></li>)}</ul>}
          <div className="plan-actions">{plan.status === 'planned' && <><button type="button" className="outline-button" disabled={busy} onClick={() => void changeStatus(plan, 'booked')}>Mark booked</button><button type="button" className="text-button" disabled={busy} onClick={() => void changeStatus(plan, 'cancelled')}>Cancel plan</button></>}{plan.status === 'cancelled' && <button type="button" className="text-button" disabled={busy} onClick={() => void removePlan(plan)}>Delete plan</button>}</div>
        </article>)}
      </div> : <div className="empty-results">Your booking plans will appear here. Select a route above to get started.</div>}
      <div className="notification-panel">
        <div className="section-heading"><div><p className="eyebrow">ACCOUNT ACTIVITY</p><h3>Notifications</h3></div><button type="button" className="text-button" onClick={() => void refresh()}>Refresh</button></div>
        {notifications.length ? <ul className="notification-list">{notifications.map((item) => <li key={item.id}><span className={`notification-dot ${item.status}`} /><div><strong>{item.title}</strong><p>{item.message}</p><small>{displayDate(item.created_at)} · {item.channel} · {item.status}</small></div></li>)}</ul> : <p className="notification-empty">No notifications yet. Reminder delivery will show here.</p>}
        <PushPreferences />
      </div>
    </>}
    <p className="planning-note">RailSwift prepares your plan and reminder; complete every booking yourself on the official railway platform. Email reminders are sent by the server’s configured email service.</p>
  </section>
}
