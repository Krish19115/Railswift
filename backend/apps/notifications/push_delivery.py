import json

from django.conf import settings
from django.utils import timezone
from pywebpush import WebPushException, webpush

from .models import NotificationLog, WebPushSubscription


def send_user_push(user, title, message, url="/", created_at=None):
    subscriptions = WebPushSubscription.objects.filter(user=user)
    if not subscriptions.exists():
        return None
    if not (settings.WEB_PUSH_PUBLIC_KEY and settings.WEB_PUSH_PRIVATE_KEY and settings.WEB_PUSH_SUBJECT):
        return None

    delivered = 0
    expired_ids = []
    for subscription in subscriptions.iterator():
        try:
            webpush(
                subscription_info=subscription.as_webpush_info(),
                data=json.dumps({"title": title, "body": message, "url": url}),
                vapid_private_key=settings.WEB_PUSH_PRIVATE_KEY,
                vapid_claims={"sub": settings.WEB_PUSH_SUBJECT},
                ttl=3600,
            )
            delivered += 1
        except WebPushException as exc:
            if exc.response is not None and exc.response.status_code in (404, 410):
                expired_ids.append(subscription.id)
        except Exception:  # noqa: BLE001 - one bad endpoint must not stop other deliveries
            continue

    if expired_ids:
        WebPushSubscription.objects.filter(id__in=expired_ids).delete()
    now = created_at or timezone.now()
    return NotificationLog.objects.create(
        user=user,
        kind="booking_reminder",
        channel="push",
        title=title,
        message=message,
        status="sent" if delivered else "failed",
        sent_at=now if delivered else None,
    )
