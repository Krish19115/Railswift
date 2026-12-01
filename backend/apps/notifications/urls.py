from django.urls import path

from .views import NotificationListView, WebPushConfigView, WebPushSubscriptionDeleteView, WebPushSubscriptionListCreateView

urlpatterns = [
    path("", NotificationListView.as_view(), name="notification-list"),
    path("push-config/", WebPushConfigView.as_view(), name="web-push-config"),
    path("push-subscriptions/", WebPushSubscriptionListCreateView.as_view(), name="web-push-subscriptions"),
    path("push-subscriptions/<int:subscription_id>/", WebPushSubscriptionDeleteView.as_view(), name="web-push-subscription-delete"),
]
