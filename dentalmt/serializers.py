from rest_framework import serializers
from .models import *
from django.contrib.auth.models import User
from decimal import Decimal
from django.conf import settings
import requests

        
class ReviewSerializer(serializers.ModelSerializer):
    class Meta:
        model = Review
        fields = ['id', 'rating', 'comment', 'buyer']  # Add other fields if needed
        
class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ['id', 'username', 'email', 'is_staff', 'is_active']


# Serializer for user registration
class RegistrationSerializer(serializers.Serializer):
    username = serializers.CharField(max_length=150)
    email = serializers.EmailField()
    password = serializers.CharField(write_only=True)
    password2 = serializers.CharField(write_only=True)
    # Optional: frontend should supply a captcha token (e.g. reCAPTCHA)
    captcha_token = serializers.CharField(write_only=True, required=False, allow_blank=True)

    def validate(self, data):
        if data['password'] != data['password2']:
            raise serializers.ValidationError('Passwords do not match')
        if User.objects.filter(username=data['username']).exists():
            raise serializers.ValidationError('Username already exists')
        if User.objects.filter(email=data['email']).exists():
            raise serializers.ValidationError('Email already in use')

        # If RECAPTCHA secret is configured, require and validate captcha token
        secret = getattr(settings, 'RECAPTCHA_SECRET', None)
        token = data.get('captcha_token')
        if secret:
            if not token:
                raise serializers.ValidationError('Captcha token is required')
            try:
                resp = requests.post('https://www.google.com/recaptcha/api/siteverify', data={
                    'secret': secret,
                    'response': token,
                }, timeout=5)
                result = resp.json()
                if not result.get('success'):
                    raise serializers.ValidationError('Invalid captcha')
            except requests.RequestException:
                raise serializers.ValidationError('Captcha verification failed')
        return data

    def create(self, validated_data):
        username = validated_data['username']
        email = validated_data['email']
        password = validated_data['password']
        user = User.objects.create_user(username=username, email=email, password=password)
        # Create a buyer profile for this user
        try:
            UserProfile.objects.create(user=user, user_type='buyer')
        except Exception:
            # If profile creation fails, still return created user
            pass
        return user

class ProductSerializer(serializers.ModelSerializer):
    supplier_name = serializers.SerializerMethodField()
    supplier_profile_picture = serializers.SerializerMethodField()
    supplier_geolocation = serializers.SerializerMethodField()
    # Make supplier read-only; the API will set it from the authenticated user
    supplier = serializers.PrimaryKeyRelatedField(read_only=True)
    reviews = ReviewSerializer(many=True, read_only=True)

    class Meta:
        model = Product
        fields = [
            'id', 'name', 'image', 'price', 'brand', 'quantity', 'expiration_date', 'delivery_time',
            'popularity', 'supplier', 'reviews', 'supplier_name', 'supplier_profile_picture','bought_items',
                'price_percentage', 'added_amount', 'extra_price', 'supplier_geolocation'
        ]
        extra_kwargs = {
            'supplier': {'read_only': True},
            'added_amount': {'read_only': True},
            'extra_price': {'read_only': True},
        }

    def create(self, validated_data):
        # Let model defaults handle price_percentage; ensure save() computes derived fields
        instance = super().create(validated_data)
        instance.save()
        return instance

    def update(self, instance, validated_data):
        instance = super().update(instance, validated_data)
        instance.save()
        return instance

    def get_supplier_name(self, obj):
        if obj.supplier and obj.supplier.user:
            return obj.supplier.user.username
        return None

    def get_supplier_geolocation(self, obj):
        try:
            if obj.supplier and obj.supplier.user and hasattr(obj.supplier.user, 'profile'):
                return obj.supplier.user.profile.geolocation
        except Exception:
            pass
        return None

    def get_supplier_profile_picture(self, obj):
        request = self.context.get('request', None)
        if obj.supplier and hasattr(obj.supplier.user, 'profile'):
            profile_picture = obj.supplier.user.profile.profile_picture
            if profile_picture:
                url = profile_picture.url if hasattr(profile_picture, 'url') else str(profile_picture)
                # If absolute URL is needed
                if request is not None:
                    return request.build_absolute_uri(url)
                else:
                    # Fallback: manually prepend host if request is not available
                    return f'http://127.0.0.1:8000{url}'
        return None

class SupplierSerializer(serializers.ModelSerializer):
    class Meta:
        model = SupplierProfile
        fields = '__all__'

class CartItemSerializer(serializers.ModelSerializer):
    product = serializers.PrimaryKeyRelatedField(
        queryset=Product.objects.all()   # ensures you can POST product id
    )

    class Meta:
        model = CartItem
        fields = ['id', 'buyer', 'product', 'quantity', 'price']
    def create(self, validated_data):
        product = validated_data['product']
        validated_data['price'] = product.price
        return super().create(validated_data)


class OrderSerializer(serializers.ModelSerializer):
    class Meta:
        model = Order
        fields = '__all__'

    def create(self, validated_data):
        user = validated_data['buyer']
        validated_data['buyer_name'] = user.username
        if hasattr(user, 'profile') and user.profile.profile_picture:
            validated_data['buyer_picture'] = user.profile.profile_picture
        return super().create(validated_data)

class OrderHistorySerializer(serializers.ModelSerializer):
    class Meta:
        model = Order
        fields = ['id', 'invoice_number', 'status', 'created_at', 'total_price', 'is_reordered']

class UserProfileSerializer(serializers.ModelSerializer):
    class Meta:
        model = UserProfile
        fields = '__all__'

class DeliveryRequestSerializer(serializers.ModelSerializer):
    class Meta:
        model = DeliveryRequest
        fields = '__all__'

class NotificationSerializer(serializers.ModelSerializer):
    class Meta:
        model = Notification
        fields = '__all__'

class FAQSerializer(serializers.ModelSerializer):
    class Meta:
        model = FAQ
        fields = '__all__'

class SupportTicketSerializer(serializers.ModelSerializer):
    class Meta:
        model = SupportTicket
        fields = '__all__'

class AppSettingSerializer(serializers.ModelSerializer):
    class Meta:
        model = AppSetting
        fields = '__all__'

class UserSerializer(serializers.ModelSerializer):
    profile = UserProfileSerializer(read_only=True)

    class Meta:
        model = User
        fields = ['id', 'username', 'email', 'is_staff', 'is_active', 'profile']

class CreditCardSerializer(serializers.ModelSerializer):
    class Meta:
        model = CreditCard
        fields = [
            'id', 'user', 'card_number', 'expiry_date', 'card_holder_name',
            'cvv_code', 'payment_method_id', 'created_at'
        ]

# Django: serializers.py (add this serializer)
class CourierPackageSerializer(serializers.ModelSerializer):
    class Meta:
        model = CourierPackage
        fields = ['id', 'order', 'courier', 'earning', 'status', 'created_at']


class SupplierInventorySerializer(serializers.ModelSerializer):
    product_name = serializers.CharField(source='product.name', read_only=True)
    supplier = serializers.PrimaryKeyRelatedField(read_only=True)
    # Expose some product fields for convenience in frontend
    product_expiration_date = serializers.CharField(source='product.expiration_date', read_only=True)
    product_price = serializers.SerializerMethodField()
    product_quantity = serializers.IntegerField(source='product.quantity', read_only=True)
    product_brand = serializers.CharField(source='product.brand', read_only=True)
    product_image = serializers.CharField(source='product.image', read_only=True)

    def get_product_price(self, obj):
        try:
            return str(obj.product.price)
        except Exception:
            return None

    class Meta:
        model = SupplierInventory
        fields = [
            'id', 'supplier', 'product', 'product_name', 'item_type', 'quantity',
            'last_updated', 'total_sales', 'expired_products', 'out_of_stock',
            'total_profit', 'remaining_items', 'bought_items',
            'product_expiration_date', 'product_price', 'product_quantity', 'product_brand', 'product_image'
        ]
