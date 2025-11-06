from rest_framework import serializers
from .models import *
from django.contrib.auth.models import User


        
class ReviewSerializer(serializers.ModelSerializer):
    class Meta:
        model = Review
        fields = ['id', 'rating', 'comment', 'buyer']  # Add other fields if needed
        
class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ['id', 'username', 'email', 'is_staff', 'is_active']

class ProductSerializer(serializers.ModelSerializer):
    supplier_name = serializers.SerializerMethodField()
    supplier_profile_picture = serializers.SerializerMethodField()
    reviews = ReviewSerializer(many=True, read_only=True)

    class Meta:
        model = Product
        fields = [
            'id', 'name', 'image', 'price', 'brand', 'quantity', 'expiration_date', 'delivery_time',
            'popularity', 'supplier', 'reviews', 'supplier_name', 'supplier_profile_picture'
        ]

    def get_supplier_name(self, obj):
        if obj.supplier and obj.supplier.user:
            return obj.supplier.user.username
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

    class Meta:
        model = SupplierInventory
        fields = ['id', 'supplier', 'product', 'product_name', 'item_type', 'quantity', 'last_updated']
