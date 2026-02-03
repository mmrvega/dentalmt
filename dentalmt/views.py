from rest_framework import generics
from rest_framework.decorators import action
from rest_framework.decorators import api_view
from rest_framework.response import Response # Also import Response if you use it
from rest_framework.response import Response
from rest_framework.permissions import IsAdminUser, DjangoModelPermissions, IsAuthenticated, BasePermission, AllowAny
from .models import *
from .serializers import *
from django.contrib.auth.models import User
from rest_framework import serializers
from django_filters.rest_framework import DjangoFilterBackend
from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework import status
from rest_framework.exceptions import ValidationError
from django.shortcuts import render, redirect
from django.contrib.auth import authenticate, login
from django.core.cache import cache
from django.utils import timezone
from datetime import timedelta
from .forms import LoginForm
from altcha import ChallengeOptions, create_challenge, verify_solution
import datetime  # Add this!
from django.http import JsonResponse
from django.conf import settings
LOCK_MINUTES = 15
FAIL_LIMIT = 5

def _client_key(request):
    ip = request.META.get("REMOTE_ADDR", "unknown")
    return f"login_fail:{ip}"
def get_altcha_challenge(request):
    """
    This view replaces AltchaChallengeView. 
    It creates a challenge locally on your Ubuntu server.
    """
    options = ChallengeOptions(
        hmac_key=settings.ALTCHA_HMAC_KEY,
        max_number=50000, # Complexity: higher = more CPU work for the Flutter app
        expires=datetime.datetime.now() + datetime.timedelta(minutes=15)
    )
    
    # Generate the challenge object
    chal = create_challenge(options)
    
    # Return as JSON for your Flutter app
    return JsonResponse(chal.__dict__)

@api_view(['POST'])
def verify_captcha_view(request):
    payload = request.data.get('altcha') # String from Flutter widget
    
    # The new verify_solution returns a tuple: (is_valid, error_message)
    is_valid, err = verify_solution(
        payload=payload,
        hmac_key=settings.ALTCHA_HMAC_KEY,
        check_expires=True
    )

    if not is_valid:
        return JsonResponse({"error": f"Invalid Captcha: {err}"}, status=400)
    
    return JsonResponse({"success": True})
def login_view(request):
    key = _client_key(request)
    data = cache.get(key) or {"count": 0, "first": timezone.now()}
    count = data["count"]

    show_captcha = count >= FAIL_LIMIT

    if request.method == "POST":
        form = LoginForm(request.POST, show_captcha=show_captcha)
        if form.is_valid():
            user = authenticate(username=form.cleaned_data["username"],
                                password=form.cleaned_data["password"])
            if user:
                login(request, user)
                cache.delete(key)  # reset on success
                return redirect("home")
            else:
                # increment and (re)set expiry
                now = timezone.now()
                if data["count"] == 0:
                    data = {"count": 1, "first": now}
                else:
                    data["count"] += 1
                cache.set(key, data, LOCK_MINUTES * 60)
                if data["count"] >= FAIL_LIMIT:
                    remaining = (data["first"] + timedelta(minutes=LOCK_MINUTES) - now).seconds // 60
                    form.add_error(None, f"Too many attempts - try again in {remaining} minutes or complete the CAPTCHA.")
    else:
        form = LoginForm(show_captcha=show_captcha)

    return render(request, "login.html", {"form": form, "show_captcha": show_captcha})

class IsAdmin(BasePermission):
    def has_permission(self, request, view):
        return hasattr(request.user, 'profile') and request.user.profile.user_type == 'admin'

class IsSupplier(BasePermission):
    def has_permission(self, request, view):
        return hasattr(request.user, 'profile') and request.user.profile.user_type == 'supplier' or IsAdmin().has_permission(request, view)

class IsBuyer(BasePermission):
    def has_permission(self, request, view):
        return hasattr(request.user, 'profile') and request.user.profile.user_type == 'buyer' or IsAdmin().has_permission(request, view)

class IsCourier(BasePermission):
    def has_permission(self, request, view):
        return hasattr(request.user, 'profile') and request.user.profile.user_type == 'courier' or IsAdmin().has_permission(request, view)

class ProductListCreateView(generics.ListCreateAPIView):
    queryset = Product.objects.all()
    serializer_class = ProductSerializer
    filter_backends = [DjangoFilterBackend]
    filterset_fields = ['id'] 
    filterset_fields = ['supplier']

    def get_permissions(self):
        if self.request.method == 'GET':
            return [IsAuthenticated()]
        # Only supplier and admin can POST (create)
        return [IsSupplier()]

    def perform_create(self, serializer):
        # Attach supplier automatically from the authenticated user's profile
        supplier_profile = None
        try:
            if hasattr(self.request.user, 'profile'):
                supplier_profile = self.request.user.profile.supplier_profile
            if not supplier_profile:
                supplier_profile = SupplierProfile.objects.filter(user=self.request.user).first()
        except Exception:
            supplier_profile = None

        # If the current user is admin, allow specifying supplier explicitly in the payload
        user = self.request.user
        try:
            if hasattr(user, 'profile') and user.profile.user_type == 'admin':
                supplier_pk = self.request.data.get('supplier')
                if supplier_pk:
                    try:
                        supplier_profile = SupplierProfile.objects.get(pk=supplier_pk)
                    except SupplierProfile.DoesNotExist:
                        raise ValidationError(f'Supplier with id {supplier_pk} does not exist')
                else:
                    raise ValidationError('Admin must provide a supplier id when creating a product')

        except Exception:
            pass

        if supplier_profile is None:
            raise ValidationError('Authenticated user does not have an associated SupplierProfile')

        serializer.save(supplier=supplier_profile)

class ProductDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = Product.objects.all()
    serializer_class = ProductSerializer
    

    def get_permissions(self):
        if self.request.method == 'GET':
            return [IsAuthenticated()]
        # Only supplier and admin can update/delete
        return [IsSupplier()]

    def perform_update(self, serializer):
        # Ensure supplier cannot be reassigned by the client; keep existing supplier
        instance = serializer.instance
        supplier_profile = instance.supplier
        serializer.save(supplier=supplier_profile)

class CartItemListCreateView(generics.ListCreateAPIView):
    serializer_class = CartItemSerializer
    permission_classes = [IsBuyer]
    filter_backends = [DjangoFilterBackend]
    filterset_fields = ['buyer']

    def get_queryset(self):
        # Only show items for the logged-in user
        return CartItem.objects.filter(buyer=self.request.user)

    def perform_create(self, serializer):
        buyer = self.request.user
        product = serializer.validated_data['product']
        quantity = serializer.validated_data.get('quantity', 1)

        # Always use the current product price
        product_price = product.price

        # Check if cart item exists
        cart_item, created = CartItem.objects.get_or_create(
            buyer=buyer,
            product=product,
            defaults={'quantity': quantity, 'price': product_price}
        )

        if not created:
            # If it exists, just update the quantity and price
            cart_item.quantity += quantity
            cart_item.price = product_price
            cart_item.save()


class CartItemDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = CartItem.objects.all()
    serializer_class = CartItemSerializer
    permission_classes = [IsBuyer]

class OrderListCreateView(generics.ListCreateAPIView): # this permossio woooooooooooooooooooooorks
    queryset = Order.objects.all()
    serializer_class = OrderSerializer
    def get_permissions(self):
        if self.request.method == 'GET':
            return [IsAuthenticated()]
        # Allow either buyer or courier (logical OR)
        return [IsBuyer() if IsBuyer().has_permission(self.request, self) else IsCourier()]

    def get_queryset(self):
        """Filter orders for suppliers so they only see their own orders.

        - Admin: see all orders
        - Supplier: see orders where Order.supplier == their SupplierProfile
        - Others: fall back to default queryset (all) to preserve existing behaviour
        """
        user = getattr(self.request, 'user', None)
        # Safety: if no user or unauthenticated, return empty
        if user is None or not user.is_authenticated:
            return Order.objects.none()

        # Admin users see everything
        if hasattr(user, 'profile') and user.profile.user_type == 'admin':
            return Order.objects.all()

        # Supplier users: map to SupplierProfile and filter orders by supplier
        try:
            supplier_profile = None
            if hasattr(user, 'profile'):
                supplier_profile = user.profile.supplier_profile
            if not supplier_profile:
                supplier_profile = SupplierProfile.objects.filter(user=user).first()
            if supplier_profile:
                return Order.objects.filter(supplier=supplier_profile)
        except Exception:
            pass

        # Default: return all (keeps existing behaviour for buyers/couriers)
        return Order.objects.all()

    def perform_create(self, serializer):
        # Check for reorder: if an order with same buyer and items exists, set is_reordered=True
        buyer = self.request.data.get('buyer')
        items = self.request.data.get('items', [])
        # Find any previous order with same buyer and items
        previous_orders = Order.objects.filter(buyer_id=buyer)
        is_reordered = False
        for order in previous_orders:
            order_item_ids = set(order.items.values_list('id', flat=True))
            if set(items) == order_item_ids:
                is_reordered = True
                break
        
        # Save the order first to get an ID
        serializer.save(is_reordered=is_reordered)
        order = serializer.instance

        # Automatically create a notification for the new order.
        # If this order is a per-supplier order (order.supplier is set) notify the supplier user.
        # Otherwise notify the buyer as before.
        try:
            recipient = None
            if getattr(order, 'supplier', None):
                # Notify supplier user
                supplier_profile = order.supplier
                if supplier_profile and supplier_profile.user:
                    recipient = supplier_profile.user
            if recipient is None:
                recipient = order.buyer

            Notification.objects.create(
                user=recipient,
                title=f"New Order #{order.id}",
                message=f"You have a new order #{order.id} with {order.items.count()} items.",
                notification_type='order',
                order_id=order
            )
        except Exception:
            # Do not raise from view on notification failure
            pass

class IsOrderCourierOrAdmin(BasePermission):
    def has_object_permission(self, request, view, obj):
        # Allow admin
        if hasattr(request.user, 'profile') and request.user.profile.user_type == 'admin':
            return True
        # Allow courier assigned to this order's courier package
        try:
            courier_package = CourierPackage.objects.get(order=obj)
            return courier_package.courier == request.user
        except CourierPackage.DoesNotExist:
            return False


class IsOrderCourierSupplierOrAdmin(BasePermission):
    def has_object_permission(self, request, view, obj):
        # Allow admin
        user = request.user
        if hasattr(user, 'profile') and user.profile.user_type == 'admin':
            return True

        # Allow courier assigned to this order's courier package
        try:
            courier_package = CourierPackage.objects.get(order=obj)
            if courier_package.courier == user:
                return True
        except CourierPackage.DoesNotExist:
            pass

        # Allow supplier who owns this order (Order.supplier)
        try:
            if hasattr(user, 'profile') and user.profile.user_type == 'supplier':
                supplier_profile = user.profile.supplier_profile
                if not supplier_profile:
                    supplier_profile = SupplierProfile.objects.filter(user=user).first()
                if supplier_profile and obj.supplier == supplier_profile:
                    return True
        except Exception:
            pass

        return False

class OrderDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = Order.objects.all()
    serializer_class = OrderSerializer

    def get_permissions(self):
        if self.request.method == 'GET':
            return [IsAuthenticated()]
        # Allow admin, assigned courier, or the supplier who owns the order to update/delete
        return [IsOrderCourierSupplierOrAdmin()]

    @action(detail=False, methods=['get'])
    def history(self, request):
        user_orders = Order.objects.filter(buyer=request.user)
        serializer = OrderHistorySerializer(user_orders, many=True)
        return Response(serializer.data)

    @action(detail=True, methods=['post'])
    def reorder(self, request, pk=None):
        original_order = self.get_object()
        original_order.pk = None  # Duplicate the order (without a primary key)
        original_order.is_reordered = True  # Mark as a reordered item
        original_order.save()
        return Response({'status': 'Order placed again', 'order_id': original_order.id})

class UserProfileListCreateView(generics.ListCreateAPIView):
    serializer_class = UserProfileSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        # Only return the profile for the current user
        return UserProfile.objects.filter(user=self.request.user)

class UserProfileDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = UserProfile.objects.all()
    serializer_class = UserProfileSerializer
    permission_classes = [IsAuthenticated]

class SupplierListCreateView(generics.ListCreateAPIView):
    queryset = SupplierProfile.objects.all()
    serializer_class = SupplierSerializer
    permission_classes = [IsAuthenticated]

class SupplierDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = SupplierProfile.objects.all()
    serializer_class = SupplierSerializer
    permission_classes = [IsAuthenticated]

class DeliveryRequestListCreateView(generics.ListCreateAPIView):
    queryset = DeliveryRequest.objects.all()
    serializer_class = DeliveryRequestSerializer
    permission_classes = [IsAuthenticated]

class DeliveryRequestDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = DeliveryRequest.objects.all()
    serializer_class = DeliveryRequestSerializer
    permission_classes = [IsAuthenticated]

class NotificationListCreateView(generics.ListCreateAPIView):
    queryset = Notification.objects.all()
    serializer_class = NotificationSerializer
    permission_classes = [IsAuthenticated]

  #  def get_queryset(self):
        # Only show notifications for the current user
   #     return Notification.objects.filter(user=self.request.user)

class NotificationDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = Notification.objects.all()
    serializer_class = NotificationSerializer
    permission_classes = [IsAuthenticated]

class FAQListCreateView(generics.ListCreateAPIView):
    queryset = FAQ.objects.all()
    serializer_class = FAQSerializer
    permission_classes = [IsAuthenticated]

class FAQDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = FAQ.objects.all()
    serializer_class = FAQSerializer
    permission_classes = [IsAuthenticated]

class SupportTicketListCreateView(generics.ListCreateAPIView):
    queryset = SupportTicket.objects.all()
    serializer_class = SupportTicketSerializer
    permission_classes = [IsAuthenticated]

class SupportTicketDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = SupportTicket.objects.all()
    serializer_class = SupportTicketSerializer
    permission_classes = [IsAuthenticated]

class AppSettingListCreateView(generics.ListCreateAPIView):
    queryset = AppSetting.objects.all()
    serializer_class = AppSettingSerializer
    permission_classes = [IsAuthenticated]

class AppSettingDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = AppSetting.objects.all()
    serializer_class = AppSettingSerializer
    permission_classes = [IsAuthenticated]


class UserListView(generics.RetrieveAPIView):
    serializer_class = UserSerializer
    permission_classes = [IsAuthenticated]

    def get_object(self):
        return self.request.user


class RegisterView(APIView):
    """Allow new buyers to register."""
    permission_classes = [AllowAny]

    def post(self, request):
        serializer = RegistrationSerializer(data=request.data)
        if serializer.is_valid():
            user = serializer.save()
            data = UserSerializer(user).data
            return Response(data, status=status.HTTP_201_CREATED)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

class AddCardView(generics.ListCreateAPIView):
    queryset = CreditCard.objects.all()
    serializer_class = CreditCardSerializer
    permission_classes = [IsAuthenticated]

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)

class CourierPackageListCreateView(generics.ListCreateAPIView):
    serializer_class = CourierPackageSerializer
    permission_classes = [IsAuthenticated]
    filter_backends = [DjangoFilterBackend]
    

    def get_queryset(self):
        # Only show packages for the current courier and not delivered
        return CourierPackage.objects.filter(courier=self.request.user)

    def perform_create(self, serializer):
        serializer.save(courier=self.request.user)
class CourierPackageDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = CourierPackage.objects.all()
    serializer_class = CourierPackageSerializer
    permission_classes = [IsAuthenticated]


class SupplierInventoryListCreateView(generics.ListCreateAPIView):
    serializer_class = SupplierInventorySerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        # If admin, show all inventory; otherwise show only supplier's inventory
        if hasattr(self.request.user, 'profile') and self.request.user.profile.user_type == 'admin':
            return SupplierInventory.objects.all()
        # Map request.user to SupplierProfile
        try:
            supplier_profile = None
            # Prefer the linked supplier_profile on the user's profile
            if hasattr(self.request.user, 'profile'):
                supplier_profile = self.request.user.profile.supplier_profile
            # Fallback: find any SupplierProfile whose user is the current user
            if not supplier_profile:
                supplier_profile = SupplierProfile.objects.filter(user=self.request.user).first()
            if supplier_profile:
                return SupplierInventory.objects.filter(supplier=supplier_profile)
        except Exception:
            pass
        return SupplierInventory.objects.none()

    def perform_create(self, serializer):
        # Attach supplier automatically
        supplier_profile = None
        if hasattr(self.request.user, 'profile'):
            supplier_profile = self.request.user.profile.supplier_profile
        if not supplier_profile:
            supplier_profile = SupplierProfile.objects.filter(user=self.request.user).first()
        serializer.save(supplier=supplier_profile)


class SupplierInventoryDetailView(generics.RetrieveUpdateDestroyAPIView):
    queryset = SupplierInventory.objects.all()
    serializer_class = SupplierInventorySerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        # Supplier can only access their own inventory; admin can access all
        if hasattr(self.request.user, 'profile') and self.request.user.profile.user_type == 'admin':
            return SupplierInventory.objects.all()
        try:
            supplier_profile = self.request.user.profile.supplier_profile
            if supplier_profile:
                return SupplierInventory.objects.filter(supplier=supplier_profile)
        except Exception:
            pass
        return SupplierInventory.objects.none()