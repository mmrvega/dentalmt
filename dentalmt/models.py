from django.db import models
from django.conf import settings
from django.contrib.auth.models import User
from django.utils import timezone
from decimal import Decimal
from django.db.models.signals import post_save
from django.dispatch import receiver
from django.db.models.signals import m2m_changed
class SupplierProfile(models.Model):
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    contact_details = models.TextField()
    bank_account = models.CharField(max_length=255)
    certifications = models.FileField(upload_to='certifications/', blank=True, null=True)

    def __str__(self):
        return self.user.username

class UserProfile(models.Model):
    USER_TYPE_CHOICES = [
        ('admin', 'Admin'),
        ('supplier', 'Supplier'),
        ('buyer', 'Buyer'),
        ('courier', 'Courier'),
    ]
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='profile')
    clinic_name = models.CharField(max_length=255, blank=True, null=True, default='')
    saved_payment_method = models.CharField(max_length=100, blank=True, null=True, default='')
    support_contact = models.CharField(max_length=255, default='support@dentalapp.com', blank=True)
    profile_picture = models.ImageField(upload_to='profile_pictures/', blank=True, null=True)
    user_type = models.CharField(max_length=20, choices=USER_TYPE_CHOICES, default='')
    bank_account = models.CharField(max_length=255, blank=True, null=True, default='')
    geolocation = models.CharField(max_length=255, blank=True, null=True, default='')
    supplier_profile = models.OneToOneField(SupplierProfile, on_delete=models.SET_NULL, null=True, blank=True, related_name='user_profile')

    def __str__(self):
        return self.user.username

class Product(models.Model):
    name = models.CharField(max_length=255)
    image = models.ImageField(upload_to='products/')
    price = models.DecimalField(max_digits=10, decimal_places=2)
    # Percentage to increase the base `price` (default 5%)
    price_percentage = models.DecimalField(max_digits=5, decimal_places=2, default=Decimal('5.00'))
    # Amount added to the base price according to `price_percentage`
    added_amount = models.DecimalField(max_digits=10, decimal_places=2, default=Decimal('0.00'))
    # Final price = price + added_amount
    extra_price = models.DecimalField(max_digits=10, decimal_places=2, default=Decimal('0.00'))
    brand = models.CharField(max_length=100)
    expiration_date =models.CharField(max_length=100,blank=True, null=True)
    delivery_time = models.CharField(max_length=100,  default=timezone.now)
    popularity = models.IntegerField(default=0)
    supplier = models.ForeignKey(SupplierProfile, on_delete=models.CASCADE)
    quantity = models.PositiveIntegerField(default=0)
    # Total number of items bought from this product
    bought_items = models.PositiveIntegerField(default=0)
    
    def save(self, *args, **kwargs):
        try:
            pct = Decimal(self.price_percentage or Decimal('0'))
            base = Decimal(self.price or Decimal('0'))
            added = (base * pct) / Decimal('100')
            # round to 2 decimal places
            added = added.quantize(Decimal('0.01'))
            self.added_amount = added
            self.extra_price = (base + added).quantize(Decimal('0.01'))
        except Exception:
            # Fall back to zeros on error
            self.added_amount = Decimal('0.00')
            self.extra_price = Decimal('0.00')
        super().save(*args, **kwargs)
    def __str__(self):
        return self.name

class CartItem(models.Model):
    buyer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    product = models.ForeignKey(Product, on_delete=models.CASCADE, related_name='cart_items')
    quantity = models.PositiveIntegerField(default=1)
    price = models.DecimalField(max_digits=10, decimal_places=2, default=0)

    def __str__(self):
        return f'{self.quantity} of {self.product.name}'

class Order(models.Model):
    PAYMENT_METHODS = [
        ('cod', 'Cash on Delivery'),
        ('card', 'Card'),
        ('mobile', 'Mobile Payment'),
    ]

    STATUS_CHOICES = [
        ('preparing', 'Preparing'),
        ('pickingup', 'Pickingup'),
        ('intransit', 'In Transit'),
        ('delivered', 'Delivered'),
        ('declined', 'Declined'),
    ]

    buyer = models.ForeignKey(User, on_delete=models.CASCADE)
    buyer_picture = models.ImageField(upload_to='buyer_pictures/', blank=True, null=True)
    buyer_name = models.CharField(max_length=255, blank=True, null=True)
    items = models.ManyToManyField(Product)
    total_price = models.DecimalField(max_digits=10, decimal_places=2)
    subtotal = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    delivery_fee = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    payment_method = models.CharField(max_length=10, choices=PAYMENT_METHODS)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='preparing')
    created_at = models.DateTimeField(auto_now_add=True)
    delivery_time = models.DateTimeField(blank=True, null=True)
    geolocation = models.CharField(max_length=100, blank=True, null=True)
    invoice_number = models.CharField(max_length=100, unique=True)
    is_reordered = models.BooleanField(default=False)
    # Optional: link an Order to a specific Supplier when creating per-supplier orders
    supplier = models.ForeignKey(SupplierProfile, on_delete=models.SET_NULL, null=True, blank=True)

    def __str__(self):
        return f'Order {self.id} by {self.buyer.username}'

    def save(self, *args, **kwargs):
        # Set buyer_name from user
        if not self.buyer_name:
            self.buyer_name = self.buyer.username
        # Set buyer_picture from user profile
        if not self.buyer_picture and hasattr(self.buyer, 'profile'):
            if self.buyer.profile.profile_picture:
                self.buyer_picture = self.buyer.profile.profile_picture
        super().save(*args, **kwargs)


# When products are added to an Order (ManyToMany), create SupplierOrder entries
@receiver(m2m_changed, sender=Order.items.through)
def create_supplier_orders_on_items(sender, instance, action, reverse, model, pk_set, **kwargs):
    """
    When items are added to an Order, create one SupplierOrder per product (linked to the Order)
    and update the Product.quantity and Product.bought_items accordingly.
    Assumes each added product corresponds to a single quantity purchased. If you store
    per-item quantities elsewhere, adjust this logic accordingly.
    """
    if action != 'post_add':
        return
    try:
        for pid in pk_set:
            try:
                prod = Product.objects.get(pk=pid)
            except Product.DoesNotExist:
                continue
            # create SupplierOrder if not already present for this order+product
            SupplierOrder.objects.get_or_create(
                order=instance,
                product=prod,
                defaults={'buyer': instance.buyer, 'status': 'pending'},
            )
            # decrement product quantity by 1 and increment bought_items
            if prod.quantity > 0:
                prod.quantity = max(0, prod.quantity - 1)
            prod.bought_items = (prod.bought_items or 0) + 1
            prod.save()
    except Exception:
        # don't raise from signal
        pass

class Review(models.Model):
    product = models.ForeignKey(Product, on_delete=models.CASCADE, related_name='reviews')
    buyer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    rating = models.IntegerField()
    comment = models.TextField()

    def __str__(self):
        return f'Review for {self.product.name} by {self.buyer.username}'

class FAQ(models.Model):
    question = models.CharField(max_length=255)
    answer = models.TextField()

    def __str__(self):
        return self.question

class AppSetting(models.Model):
    LANGUAGE_CHOICES = [
        ('en', 'English'),
        ('ar', 'Arabic'),
    ]
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    language = models.CharField(max_length=20, choices=LANGUAGE_CHOICES)
    secure_password_change_enabled = models.BooleanField(default=True)

class Notification(models.Model):
    notification_type = [
        ('order', 'Order'),
        ('pickup', 'Pickup'),
        ('arrivel', 'Arrviel'),
        ('system', 'System'),
    ]
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    title = models.CharField(max_length=255)
    message = models.TextField()
    created_at = models.DateTimeField(auto_now_add=True)
    notification_type = models.CharField(max_length=20, choices=notification_type, default='system')
    order_id = models.OneToOneField(Order, on_delete=models.CASCADE, null=True, blank=True, related_name='notification_order')

class ProductSearchIndex(models.Model):
    product = models.ForeignKey(Product, on_delete=models.CASCADE)
    keywords = models.TextField()

class SupplierOrder(models.Model):
    STATUS_CHOICES = [
        ('pending', 'Pending'),
        ('accepted', 'Accepted'),
        ('rejected', 'Rejected'),
        ('ready', 'Ready'),
        ('pickup', 'Pickup'),
    ]
    # Make order nullable to avoid migration issues when adding this field
    # to an existing table. After creating and applying migrations you can
    # backfill or make this non-nullable in a subsequent migration.
    order = models.ForeignKey(Order, on_delete=models.CASCADE, related_name='supplier_orders', null=True, blank=True)
    product = models.ForeignKey(Product, on_delete=models.CASCADE)
    buyer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES)
    created_at = models.DateTimeField(auto_now_add=True)
    class Meta:
        unique_together = ('order', 'product')

class DeliveryRequest(models.Model):
    STATUS_CHOICES = [
        ('available', 'Available'),
        ('accepted', 'Accepted'),
        ('in_transit', 'In Transit'),
        ('delivered', 'Delivered'),
    ]
    supplier_order = models.OneToOneField(SupplierOrder, on_delete=models.CASCADE)
    courier = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True, blank=True)
    pickup_location = models.CharField(max_length=255)
    dropoff_location = models.CharField(max_length=255)
    earnings = models.DecimalField(max_digits=7, decimal_places=2)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES)
    proof_of_delivery = models.ImageField(upload_to='proofs/', blank=True, null=True)

class SalesHistory(models.Model):
    supplier = models.ForeignKey(SupplierProfile, on_delete=models.CASCADE)
    total_revenue = models.DecimalField(max_digits=10, decimal_places=2)
    number_of_orders = models.PositiveIntegerField()
    buyer_rating = models.DecimalField(max_digits=3, decimal_places=2)
    export_file = models.FileField(upload_to='sales_exports/', blank=True, null=True)

class SupportTicket(models.Model):
    STATUS_CHOICES = [
        ('open', 'Open'),
        ('closed', 'Closed'),
    ]
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    subject = models.CharField(max_length=255)
    message = models.TextField()
    status = models.CharField(max_length=20, choices=STATUS_CHOICES)
    created_at = models.DateTimeField(auto_now_add=True)

class CreditCard(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    card_number = models.CharField(max_length=32)
    expiry_date = models.CharField(max_length=10)
    card_holder_name = models.CharField(max_length=255)
    cvv_code = models.CharField(max_length=10)
    payment_method_id = models.CharField(max_length=64)
    created_at = models.DateTimeField(auto_now_add=True)

    def __str__(self):
        return f"{self.card_holder_name} ({self.card_number[-4:]})"

class CourierPackage(models.Model):
    STATUS_CHOICES = [
        ('on_transit', 'On Transit'),
        ('delivered', 'Delivered'),
    ]
    order = models.OneToOneField(Order, on_delete=models.CASCADE)
    courier = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    earning = models.DecimalField(max_digits=10, decimal_places=2)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='on_transit')
    created_at = models.DateTimeField(auto_now_add=True)


class SupplierInventory(models.Model):
    """Track stock levels for a supplier's products and item types."""
    supplier = models.ForeignKey(SupplierProfile, on_delete=models.CASCADE, related_name='inventory')
    product = models.ForeignKey(Product, on_delete=models.CASCADE)
    item_type = models.CharField(max_length=100, help_text='Variant or type name (e.g. size, color, pack)')
    quantity = models.PositiveIntegerField(default=0)
    # Statistics / summary fields for inventory management
    total_sales = models.PositiveIntegerField(default=0, help_text='Total number of items sold')
    expired_products = models.PositiveIntegerField(default=0, help_text='Count of expired items')
    out_of_stock = models.PositiveIntegerField(default=0, help_text='Count of out-of-stock items')
    total_profit = models.DecimalField(max_digits=12, decimal_places=2, default=0.00, help_text='Total profit from sales for this inventory entry')
    # Additional inventory counters
    remaining_items = models.PositiveIntegerField(default=0, help_text='Remaining items currently available')
    bought_items = models.PositiveIntegerField(default=0, help_text='Total items purchased by buyers for this product/variant')
    last_updated = models.DateTimeField(auto_now=True)

    class Meta:
        unique_together = ('supplier', 'product', 'item_type')
        ordering = ['-last_updated']

    def __str__(self):
        return f"{self.supplier.user.username} - {self.product.name} ({self.item_type}): {self.quantity}"


# Keep SupplierInventory in sync with Product where appropriate
@receiver(post_save, sender=Product)
def sync_inventory_on_product_save(sender, instance, created, **kwargs):
    """
    When a Product is saved, sync related SupplierInventory rows so the
    frontend can display consistent remaining counts. This will set
    remaining_items to the Product.quantity for all inventory rows linked
    to this product. It also updates last_updated timestamp.
    """
    try:
        # Avoid circular import issues; SupplierInventory is defined above
        SupplierInventory.objects.filter(product=instance).update(
            remaining_items=instance.quantity,
            last_updated=timezone.now(),
        )
    except Exception:
        # Be defensive: do not raise from signal handler
        pass


# When a SupplierOrder status changes, check if all supplier orders for the parent Order
# have been accepted; if so, update the main Order.status to 'pickingup'.
@receiver(post_save, sender=SupplierOrder)
def update_order_status_on_supplierorder(sender, instance, created, **kwargs):
    try:
        order = instance.order
        # Fetch all supplier orders for this order
        supplier_orders = SupplierOrder.objects.filter(order=order)
        if supplier_orders.exists() and all(so.status == 'accepted' for so in supplier_orders):
            # set main order status to pickingup if not already
            if order.status != 'pickingup':
                order.status = 'pickingup'
                order.save()
    except Exception:
        pass