from django.conf import settings
from rest_framework import generics, permissions, status
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import NotificationLog, WebPushSubscription
from .push_crypto import WebPushConfigurationError
from .serializers import NotificationLogSerializer, WebPushSubscriptionSerializer


class NotificationListView(generics.ListAPIView):
    permission_classes = [permissions.IsAuthenticated]
    serializer_class = NotificationLogSerializer

    def get_queryset(self):
        return NotificationLog.objects.filter(user=self.request.user)[:100]


class WebPushConfigView(APIView):
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        enabled = bool(
            settings.WEB_PUSH_PUBLIC_KEY
            and settings.WEB_PUSH_PRIVATE_KEY
            and settings.WEB_PUSH_SUBJECT
            and settings.WEB_PUSH_ENCRYPTION_KEY
        )
        return Response({"enabled": enabled, "public_key": settings.WEB_PUSH_PUBLIC_KEY if enabled else ""})


class WebPushSubscriptionListCreateView(generics.ListCreateAPIView):
    permission_classes = [permissions.IsAuthenticated]
    serializer_class = WebPushSubscriptionSerializer

    def get_queryset(self):
        return WebPushSubscription.objects.filter(user=self.request.user)

    def create(self, request, *args, **kwargs):
        if not (
            settings.WEB_PUSH_PUBLIC_KEY
            and settings.WEB_PUSH_PRIVATE_KEY
            and settings.WEB_PUSH_SUBJECT
            and settings.WEB_PUSH_ENCRYPTION_KEY
        ):
            return Response({"detail": "Web push is not configured on this server."}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        try:
            serializer = self.get_serializer(data=request.data)
            serializer.is_valid(raise_exception=True)
            self.perform_create(serializer)
        except WebPushConfigurationError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        return Response(serializer.data, status=status.HTTP_201_CREATED)


class WebPushSubscriptionDeleteView(generics.DestroyAPIView):
    permission_classes = [permissions.IsAuthenticated]
    serializer_class = WebPushSubscriptionSerializer
    lookup_url_kwarg = "subscription_id"

    def get_queryset(self):
        return WebPushSubscription.objects.filter(user=self.request.user)
