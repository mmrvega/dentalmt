from django.contrib import admin
from django.urls import path
from .views import (
    ProductListCreateView, ProductDetailView,
    CartItemListCreateView, CartItemDetailView,
    OrderListCreateView, OrderDetailView,
    UserProfileListCreateView, UserProfileDetailView,
    SupplierListCreateView, SupplierDetailView,
    DeliveryRequestListCreateView, DeliveryRequestDetailView,
    NotificationListCreateView, NotificationDetailView,
    FAQListCreateView, FAQDetailView,
    SupportTicketListCreateView, SupportTicketDetailView,
    AppSettingListCreateView, AppSettingDetailView,
    UserListView, # add this import
    RegisterView,
    AddCardView,
    CourierPackageListCreateView, CourierPackageDetailView
    , SupplierInventoryListCreateView, SupplierInventoryDetailView
)
from django.conf import settings
from django.conf.urls.static import static
from rest_framework_simplejwt import views as jwt_views
from .views import get_altcha_challenge # Use the function we just defined
urlpatterns = [
    path('api/captcha/challenge/', get_altcha_challenge, name='altcha_challenge'),
    path('admin/', admin.site.urls),
    path('api/products/', ProductListCreateView.as_view(), name='product-list-create'),
    path('api/products/<int:pk>/', ProductDetailView.as_view(), name='product-detail'),
    path('api/cart/', CartItemListCreateView.as_view(), name='cartitem-list-create'),
    path('api/cart/<int:pk>/', CartItemDetailView.as_view(), name='cartitem-detail'),
    path('api/orders/', OrderListCreateView.as_view(), name='order-list-create'),
    path('api/orders/<int:pk>/', OrderDetailView.as_view(), name='order-detail'),
    path('api/profiles/', UserProfileListCreateView.as_view(), name='userprofile-list-create'),
    path('api/profiles/<int:pk>/', UserProfileDetailView.as_view(), name='userprofile-detail'),
    path('api/suppliers/', SupplierListCreateView.as_view(), name='supplier-list-create'),
    path('api/suppliers/<int:pk>/', SupplierDetailView.as_view(), name='supplier-detail'),
    path('api/delivery_requests/', DeliveryRequestListCreateView.as_view(), name='deliveryrequest-list-create'),
    path('api/delivery_requests/<int:pk>/', DeliveryRequestDetailView.as_view(), name='deliveryrequest-detail'),
    path('api/notifications/', NotificationListCreateView.as_view(), name='notification-list-create'),
    path('api/notifications/<int:pk>/', NotificationDetailView.as_view(), name='notification-detail'),
    path('api/faqs/', FAQListCreateView.as_view(), name='faq-list-create'),
    path('api/faqs/<int:pk>/', FAQDetailView.as_view(), name='faq-detail'),
    path('api/support_tickets/', SupportTicketListCreateView.as_view(), name='supportticket-list-create'),
    path('api/support_tickets/<int:pk>/', SupportTicketDetailView.as_view(), name='supportticket-detail'),
    path('api/app_settings/', AppSettingListCreateView.as_view(), name='appsetting-list-create'),
    path('api/app_settings/<int:pk>/', AppSettingDetailView.as_view(), name='appsetting-detail'),
    path('api/users/', UserListView.as_view(), name='user-list'), #hacking bug
    path('api/token/', jwt_views.TokenObtainPairView.as_view(), name='token_obtain_pair'),
    path('api/token/refresh/', jwt_views.TokenRefreshView.as_view(), name='token_refresh'),
    path('api/register/', RegisterView.as_view(), name='register'),
    path('api/add-card/', AddCardView.as_view()),
    path('api/courier_package/', CourierPackageListCreateView.as_view()),
    path('api/courier_package/<int:pk>/', CourierPackageDetailView.as_view()),
    path('api/supplierinventory/', SupplierInventoryListCreateView.as_view(), name='supplierinventory-list-create'),
    path('api/supplierinventory/<int:pk>/', SupplierInventoryDetailView.as_view(), name='supplierinventory-detail'),
]

if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)

