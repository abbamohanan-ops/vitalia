import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileService {
  static Future<void> ensureOwnerProfile(User user) async {
    final client = Supabase.instance.client;
    final displayName = (user.userMetadata?['display_name'] as String?)?.trim();
    await client.from('health_profiles').upsert({
      'owner_user_id': user.id,
      'display_name': displayName == null || displayName.isEmpty ? 'Abba' : displayName,
      'timezone': 'Asia/Kolkata',
    }, onConflict: 'owner_user_id');
  }
}
