class UserModel {
  final int id;
  final String? username;
  final String? email;
  final bool? isStaff;
  final bool? isActive;
  final ProfileModel? profile;

  UserModel({
    required this.id,
    this.username,
    this.email,
    this.isStaff,
    this.isActive,
    this.profile,
  });

  factory UserModel.fromJson(dynamic json) {
    // Accepts both Map<String, dynamic> and List with one Map
    if (json is List && json.isNotEmpty) {
      json = json[0];
    }
    if (json is Map<String, dynamic>) {
      return UserModel(
        id: json['id'],
        username: json['username'],
        email: json['email'],
        isStaff: json['is_staff'],
        isActive: json['is_active'],
        profile:
            json['profile'] != null
                ? ProfileModel.fromJson(json['profile'])
                : null,
      );
    } else {
      throw Exception(
        'UserModel.fromJson expects a Map<String, dynamic> or a non-empty List',
      );
    }
  }
}

class ProfileModel {
  final int id;
  final String userType;
  final String? profilePicture;
  final String? bankAccount;
  final String? geolocation;
  final String? clinicName;
  final String? savedPaymentMethod;
  final String? supportContact;
  final int? user;
  final int? supplierProfile;

  ProfileModel({
    required this.id,
    required this.userType,
    this.profilePicture,
    this.bankAccount,
    this.geolocation,
    this.clinicName,
    this.savedPaymentMethod,
    this.supportContact,
    this.user,
    this.supplierProfile,
  });

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    return ProfileModel(
      id: json['id'],
      userType: json['user_type'],
      profilePicture:
          json['profile_picture']?.toString(), // Ensure it's a string
      bankAccount: json['bank_account'],
      geolocation: json['geolocation'],
      clinicName: json['clinic_name'],
      savedPaymentMethod: json['saved_payment_method'],
      supportContact: json['support_contact'],
      user: json['user'],
      supplierProfile: json['supplier_profile'],
    );
  }
}
