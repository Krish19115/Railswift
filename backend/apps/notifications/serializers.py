from rest_framework import serializers
from urllib.parse import urlsplit

from .models import NotificationLog, WebPushSubscription
from .push_crypto import encrypt_subscription_value, fingerprint_endpoint


class NotificationLogSerializer(serializers.ModelSerializer):
    class Meta:
        model = NotificationLog
        fields = ("id", "kind", "channel", "title", "message", "status", "created_at", "sent_at")


class WebPushSubscriptionSerializer(serializers.ModelSerializer):
    endpoint = serializers.URLField(write_only=True, max_length=2048)
    keys = serializers.DictField(write_only=True)
    endpoint_fingerprint = serializers.CharField(read_only=True)

    class Meta:
        model = WebPushSubscription
        fields = ("id", "endpoint", "keys", "endpoint_fingerprint", "created_at")
        read_only_fields = ("id", "created_at")

    def validate_endpoint(self, value):
        host = (urlsplit(value).hostname or "").lower()
        push_hosts = ("fcm.googleapis.com", "push.services.mozilla.com", "web.push.apple.com", "notify.windows.com")
        if urlsplit(value).scheme != "https" or not any(host == suffix or host.endswith(f".{suffix}") for suffix in push_hosts):
            raise serializers.ValidationError("Use a secure endpoint from a supported browser push service.")
        return value

    def validate_keys(self, value):
        if not isinstance(value.get("p256dh"), str) or not isinstance(value.get("auth"), str):
            raise serializers.ValidationError("Both p256dh and auth keys are required.")
        if len(value["p256dh"]) > 256 or len(value["auth"]) > 256:
            raise serializers.ValidationError("Push encryption keys are too long.")
        return value

    def create(self, validated_data):
        endpoint = validated_data.pop("endpoint")
        keys = validated_data.pop("keys")
        user = self.context["request"].user
        encrypted = {
            "encrypted_endpoint": encrypt_subscription_value(endpoint),
            "encrypted_p256dh": encrypt_subscription_value(keys["p256dh"]),
            "encrypted_auth": encrypt_subscription_value(keys["auth"]),
        }
        subscription, _ = WebPushSubscription.objects.update_or_create(
            user=user,
            endpoint_fingerprint=fingerprint_endpoint(endpoint),
            defaults=encrypted,
        )
        return subscription
