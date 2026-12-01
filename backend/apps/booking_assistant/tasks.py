from celery import shared_task
from django.conf import settings
from django.core.mail import send_mail
from django.utils import timezone

from apps.notifications.models import NotificationLog
from apps.notifications.push_delivery import send_user_push
from .models import BookingReminder


@shared_task
def dispatch_due_reminders():
    now = timezone.now()
    due = BookingReminder.objects.select_related("user", "booking_plan__source_station", "booking_plan__destination_station").filter(
        status="pending", remind_at__lte=now, booking_plan__status="planned"
    )
    delivered = 0
    for reminder in due.iterator():
        plan = reminder.booking_plan
        title = "Your RailSwift journey reminder"
        message = (
            f"Your planned journey from {plan.source_station.name} to {plan.destination_station.name} "
            f"is scheduled for {plan.journey_date:%d %b %Y}. Complete booking on the official railway site."
        )
        email_delivered = False
        email_error = "No email address is set on this account."
        if reminder.user.email:
            try:
                send_mail(title, message, settings.DEFAULT_FROM_EMAIL, [reminder.user.email], fail_silently=False)
                email_delivered = True
                email_error = ""
                NotificationLog.objects.create(user=reminder.user, kind="booking_reminder", title=title, message=message, status="sent", sent_at=now)
            except Exception as exc:  # noqa: BLE001 - keep one delivery failure from stopping the queue
                email_error = str(exc)[:240]
                NotificationLog.objects.create(user=reminder.user, kind="booking_reminder", title=title, message=message, status="failed")
        else:
            NotificationLog.objects.create(user=reminder.user, kind="booking_reminder", title=title, message=message, status="failed")

        push_log = send_user_push(reminder.user, title, message, "/#plans", now)
        push_delivered = push_log is not None and push_log.status == "sent"
        if email_delivered or push_delivered:
            reminder.status = "sent"
            reminder.sent_at = now
            reminder.last_error = ""
            reminder.save(update_fields=("status", "sent_at", "last_error"))
            delivered += 1
        else:
            reminder.status = "failed"
            reminder.last_error = email_error or "No reminder delivery channel is available."
            reminder.save(update_fields=("status", "last_error"))
    return {"sent": delivered}
