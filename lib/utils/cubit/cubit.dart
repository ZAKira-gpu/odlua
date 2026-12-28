// ─────────────────────────────────────────
// State: OdluaCubit
// Description: Primary state manager for user data and navigation.
// Contains: getUserData, changeBottomNavBar, screen list
// ─────────────────────────────────────────

// cubit.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax/iconsax.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:odlua/layout/dishes/add_dishes/add_dishes_screen.dart';
import 'package:odlua/layout/dishes/dishes_screen/dishes_screens.dart';
import 'package:odlua/layout/taste/seller/taste_dashboard_screen.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/activity/user_activity_screen.dart';
import 'package:odlua/layout/profile/profile_screen.dart';
import 'package:odlua/utils/cubit/states.dart';
import 'package:odlua/utils/cubit/user_model.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import '../../layout/home/home_screen.dart';
import '../helpers/cache_helper.dart';

class OdluaCubit extends Cubit<OdluaStates> {
  OdluaCubit() : super(OdluaInitialState()) {
    // Load cached seller role fields only when they belong to the currently
    // signed-in user, so approved sellers open directly on the business
    // dashboard without flashing Activity.
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final cachedUid = CacheHelper.getData(key: 'cachedRoleUid')?.toString();
    final cachedSeller = CacheHelper.getBoolean(key: 'isSeller');
    if (currentUid != null && cachedUid == currentUid && cachedSeller != null) {
      userModel = UserModel(
        uID: currentUid,
        businessApproved: cachedSeller,
        businessPillar: CacheHelper.getData(key: 'businessPillar')?.toString(),
        businessType: CacheHelper.getData(key: 'businessType')?.toString(),
      );
    }

    // Always keep userModel & role synced with FirebaseAuth state changes
    // (covers email/password login, cold-start auth restore, and sign-out).
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        _userWatch?.cancel();
        _userWatch = null;
        _watchedUid = null;
        userModel = null;
        _clearCachedSellerRole();
        emit(OdluaGetUserSuccessState());
        return;
      }
      _watchUser(user.uid);
      if (userModel?.uID != user.uid) {
        getUserData(forceRefresh: true);
      }
    });
  }

  Future<void> _cacheSellerRole(String uid, UserModel? u) async {
    await CacheHelper.saveData(key: 'cachedRoleUid', value: uid);
    await CacheHelper.putBoolean(key: 'isSeller', value: u?.isSeller ?? false);
    if (u != null && (u.businessPillar ?? '').isNotEmpty) {
      await CacheHelper.saveData(key: 'businessPillar', value: u.businessPillar);
    } else {
      await CacheHelper.removeData(key: 'businessPillar');
    }
    if (u != null && (u.businessType ?? '').isNotEmpty) {
      await CacheHelper.saveData(key: 'businessType', value: u.businessType);
    } else {
      await CacheHelper.removeData(key: 'businessType');
    }
  }

  Future<void> _clearCachedSellerRole() async {
    await CacheHelper.removeData(key: 'cachedRoleUid');
    await CacheHelper.removeData(key: 'isSeller');
    await CacheHelper.removeData(key: 'businessPillar');
    await CacheHelper.removeData(key: 'businessType');
  }
  static OdluaCubit get(context) => BlocProvider.of(context);

  UserModel? userModel;
  int currentIndex = 0;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userWatch;
  String? _watchedUid;

  /// Keeps role fields live, so approving a business in the admin dashboard
  /// or restoring a seller session switches to the business dashboard right away.
  void _watchUser(String uid) {
    if (_watchedUid == uid && _userWatch != null) return;
    _userWatch?.cancel();
    _watchedUid = uid;
    _userWatch = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .snapshots()
        .listen((s) {
      final data = s.data();
      if (data == null || FirebaseAuth.instance.currentUser?.uid != uid) return;
      _syncSellerIdentity(uid, data);
      final old = userModel;
      final next = UserModel.fromJson({...data, 'uID': uid});
      final roleChanged = old == null ||
          old.uID != next.uID ||
          old.businessApproved != next.businessApproved ||
          old.businessPillar != next.businessPillar ||
          old.businessType != next.businessType;
      userModel = next;
      _cacheSellerRole(uid, next);
      if (roleChanged) {
        emit(OdluaGetUserSuccessState());
      }
    }, onError: (e) => DebugHelper.logError('User watch failed: $e'));
  }

  /// Sellers have a single identity: the business. Keeps the user doc's
  /// name/photo and the Auth profile (used by chat) on the business name and
  /// logo; the person's own name is kept in ownerName.
  Future<void> _syncSellerIdentity(String uid, Map<String, dynamic> d) async {
    if (d['businessApproved'] != true) return;
    final biz = (d['businessName'] ?? '').toString().trim();
    if (biz.isEmpty) return;
    final logo = (d['image'] ?? d['profileImage'] ?? '').toString();
    try {
      final upd = <String, dynamic>{};
      if (d['name'] != biz) {
        upd['name'] = biz;
        upd['displayName'] = biz;
        if ((d['ownerName'] ?? '').toString().isEmpty) {
          upd['ownerName'] = (d['name'] ?? '').toString();
        }
      }
      if (logo.isNotEmpty && d['photoURL'] != logo) upd['photoURL'] = logo;
      if (upd.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set(upd, SetOptions(merge: true));
      }
      final auth = FirebaseAuth.instance.currentUser;
      if (auth == null || auth.uid != uid) return;
      if (auth.displayName != biz) await auth.updateDisplayName(biz);
      if (logo.isNotEmpty && auth.photoURL != logo) {
        await auth.updatePhotoURL(logo);
      }
    } catch (e) {
      DebugHelper.logError('Seller identity sync failed: $e');
    }
  }

  @override
  Future<void> close() {
    _authSub?.cancel();
    _userWatch?.cancel();
    return super.close();
  }

  List<BottomNavigationBarItem> getBottomItems() {
    return [
      BottomNavigationBarItem(
        icon: const Icon(
          Iconsax.home,
          size: 25,
        ),
        label: 'Home'.tr(),
      ),
      BottomNavigationBarItem(
        icon: const Icon(
          Iconsax.discover_1,
          size: 25,
        ),
        label: 'Explore'.tr(),
      ),
      BottomNavigationBarItem(
        icon: const Icon(
          Iconsax.add,
          size: 25,
        ),
        label: 'Add'.tr(),
      ),
      BottomNavigationBarItem(
        icon: const Icon(
          Icons.grid_view_rounded,
          size: 24,
        ),
        label: isSeller ? 'Dashboard'.tr() : 'activity'.tr(),
      ),
      BottomNavigationBarItem(
        icon: const Icon(
          Iconsax.user,
          size: 25,
        ),
        label: 'Profile'.tr(),
      ),
    ];
  }

  bool get isSeller => userModel?.isSeller == true;

  /// Approved restaurant / bakery / Discover business (farm, beekeeper,
  /// producer, shop): uses the full seller dashboard (orders, menu, offers).
  bool get isTasteSeller {
    final u = userModel;
    if (u == null || !u.businessApproved) return false;
    return u.businessPillar == 'taste' ||
        u.businessPillar == 'discover' ||
        kTasteBusinessTypes.contains(u.businessType) ||
        kDiscoverBusinessTypes.contains(u.businessType);
  }

  List<Widget> get screens => [
        const HomeScreen(),
        const DishesScreen(),
        const AddDishesScreen(),
        isSeller
            ? const TasteDashboardScreen()
            : const UserActivityScreen(),
        const ProfileScreen(),
      ];

  bool isDark = false;
  // Splash is always the green brand variant. The old cream/green picker was
  // for testing only, so any previously saved choice is ignored.
  bool isCreamTheme = false;

  void changeSplashTheme({bool? cream}) {
    isCreamTheme = false;
    CacheHelper.saveBoolean(key: 'isCreamTheme', value: false);
    emit(AppChangeModeState());
  }

  void changeAppMode({bool? fromShared}) {
    if (fromShared != null) {
      isDark = fromShared;
      emit(AppChangeModeState());
    } else {
      isDark = !isDark;
      CacheHelper.putBoolean(key: 'isDark', value: isDark).then((value) {
        emit(AppChangeModeState());
      });
    }
  }

  void changeBottomNavBar(int index) {
    currentIndex = index;
    emit(OdluaBottomNavBarState());
  }

  Future<void> getUserData({bool forceRefresh = false}) async {
    // Skip duplicate non-forced loads while already loading.
    if (!forceRefresh && state is OdluaGetUserLoadingState) {
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      emit(OdluaGetUserErrorState('No user logged in'));
      return;
    }

    // Always attach the live watcher so role updates arrive even if the
    // one-shot get() times out on a slow network.
    _watchUser(user.uid);
    emit(OdluaGetUserLoadingState());

    try {
      final value = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () =>
                throw TimeoutException('User data fetch timed out'),
          );

      if (value.exists && value.data() != null) {
        userModel = UserModel.fromJson({...value.data()!, 'uID': user.uid});

        // Cache the seller role fields after successful load
        await _cacheSellerRole(user.uid, userModel);

        emit(OdluaGetUserSuccessState());
      } else {
        emit(OdluaGetUserErrorState('User data not found'));
      }
    } catch (error) {
      DebugHelper.logError(error.toString());
      emit(OdluaGetUserErrorState(error.toString()));
    }
  }
}
