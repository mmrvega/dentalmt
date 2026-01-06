from django.contrib import admin
from .models import Product, CartItem, Review, SupplierProfile, UserProfile, Order,SupportTicket,CourierPackage,Notification, SupplierInventory#,Supplier,
admin.site.register(SupplierProfile)
#admin.site.register(Supplier)
admin.site.register(Product)
#admin.site.register(Category)
admin.site.register(CartItem)
admin.site.register(Review)
admin.site.register(UserProfile)
admin.site.register(Order)
admin.site.register(SupportTicket)
admin.site.register(CourierPackage)
admin.site.register(Notification)
admin.site.register(SupplierInventory)
