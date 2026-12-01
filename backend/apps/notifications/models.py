from django.conf import settings
from django.db import models


class NotificationLog(models.Model):
    CHANNEL_CHOICES = [("email", "Email"), ("push", "Push")]
    STATUS_CHOICES = [("queued", "Queued"), ("sent", "Sent"), ("failed", "Failed")]

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="notification_logs")
    kind = models.CharField(max_length=40)
    channel = models.CharField(max_length=12, choices=CHANNEL_CHOICES, default="email")
    title = models.CharField(max_length=160)
    message = models.TextField()
    status = models.CharField(max_length=12, choices=STATUS_CHOICES, default="queued")
    created_at = models.DateTimeField(auto_now_add=True)
    sent_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ("-created_at",)


class WebPushSubscription(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="web_push_subscriptions")
    endpoint_fingerprint = models.CharField(max_length=64)
    encrypted_endpoint = models.TextField()
    encrypted_p256dh = models.TextField()
    encrypted_auth = models.TextField()
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ("-created_at",)
        constraints = [models.UniqueConstraint(fields=("user", "endpoint_fingerprint"), name="unique_user_web_push_endpoint")]

    def as_webpush_info(self):
        from .push_crypto import decrypt_subscription_value

        return {
            "endpoint": decrypt_subscription_value(self.encrypted_endpoint),
            "keys": {
                "p256dh": decrypt_subscription_value(self.encrypted_p256dh),
                "auth": decrypt_subscription_value(self.encrypted_auth),
            },
        }
