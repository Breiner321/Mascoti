import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../places/place_address.dart';
import '../domain/app_user.dart';
import '../domain/auth_failure.dart';
import '../domain/registration.dart';
import 'registration_api.dart';

/// Error al guardar el perfil del dueño, con el mensaje para mostrar.
class ProfileUpdateFailure implements Exception {
  const ProfileUpdateFailure(this.message);

  final String message;

  @override
  String toString() => 'ProfileUpdateFailure($message)';
}

/// Única clase que habla con Firebase Auth / Google Sign-In (RF-01..03).
class AuthRepository {
  AuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    required RegistrationApi registrationApi,
    GoogleSignIn? googleSignIn,
    Future<void> Function()? beforeSignOut,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _beforeSignOut = beforeSignOut,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _registrationApi = registrationApi,
        _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final RegistrationApi _registrationApi;
  final GoogleSignIn _googleSignIn;

  /// Se ejecuta antes de salir, con la sesión todavía activa: borra el token
  /// FCM de users/{uid}/devices (RF-13). Sus errores no impiden salir.
  final Future<void> Function()? _beforeSignOut;

  static const _timeout = Duration(seconds: 10);
  static const _signOutTimeout = Duration(seconds: 5);

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  /// Perfil `users/{uid}` en tiempo real. Emite null si aún no existe.
  ///
  /// Un documento vacío que viene de la caché local no prueba que el usuario
  /// no esté registrado (p. ej. primer arranque sin conexión): se ignora hasta
  /// que responda el servidor, para no enviar a un usuario registrado al
  /// flujo de registro.
  Stream<AppUser?> watchUserProfile(String uid) => _firestore
      .collection('users')
      .doc(uid)
      .snapshots(includeMetadataChanges: true)
      .where((snap) => snap.exists || !snap.metadata.isFromCache)
      .map((snap) {
        final data = snap.data();
        return data == null ? null : AppUser.fromMap(snap.id, data);
      });

  /// Nombre comercial de una clínica (`clinics/{id}.nombre`), el único que se
  /// muestra para una cuenta de clínica (Cambio 1).
  Stream<String?> watchClinicName(String clinicId) => _firestore
      .collection('clinics')
      .doc(clinicId)
      .snapshots()
      .map((snap) => snap.data()?['nombre'] as String?);

  /// Abre el selector de cuentas de Google e inicia sesión en Firebase.
  /// Devuelve false si el usuario cerró el selector (RF-01, flujo alterno).
  /// Lanza [AuthFailure] si la cuenta está suspendida, no hay red u otro error.
  Future<bool> signInWithGoogle() async {
    final GoogleSignInAccount account;
    try {
      account = await _googleSignIn.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      throw const AuthFailure(AuthFailureKind.unknown);
    }

    final idToken = account.authentication.idToken;
    if (idToken == null) throw const AuthFailure(AuthFailureKind.unknown);

    try {
      await _auth
          .signInWithCredential(GoogleAuthProvider.credential(idToken: idToken))
          .timeout(_timeout);
    } on TimeoutException {
      throw const AuthFailure(AuthFailureKind.network);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(switch (e.code) {
        // La Function sincronizarSuspension deshabilita la cuenta (RF-02).
        'user-disabled' => AuthFailureKind.suspended,
        'network-request-failed' => AuthFailureKind.network,
        _ => AuthFailureKind.unknown,
      });
    }
    _touchLastLogin();
    return true;
  }

  /// Crea `users/{uid}` (y `clinics/{id}` si es clínica) de forma atómica
  /// con la Edge Function `completar-registro` de Supabase. Lanza
  /// [RegistrationFailure] (cuenta ya registrada, sin red en 10 s, datos
  /// inválidos…).
  ///
  /// Después renueva el token de Firebase: la Edge Function le agrega el dato
  /// que Supabase exige para aceptar al usuario (Storage).
  Future<void> completeRegistration(RegistrationRequest request) async {
    await _registrationApi.complete(request);
    try {
      await _auth.currentUser?.getIdToken(true);
    } catch (_) {
      // Sin red: el token se renueva solo en menos de una hora.
    }
  }

  /// RF-03: cierra la sesión local. Los listeners de Firestore se cancelan
  /// solos porque los providers dependen de la sesión.
  ///
  /// Sin conexión, Google puede fallar o no responder: igual se cierra la
  /// sesión de Firebase (el logout local tiene prioridad).
  /// Antes de salir borra el token FCM del dispositivo ([beforeSignOut]),
  /// porque después las reglas ya no lo permiten.
  Future<void> signOut() async {
    try {
      await _beforeSignOut?.call().timeout(_signOutTimeout);
    } catch (_) {
      // Sin red: el servidor marca el token inválido cuando FCM lo rechace.
    }
    try {
      await _googleSignIn.signOut().timeout(_signOutTimeout);
    } catch (_) {
      // Se ignora: Google se desconecta en el próximo inicio de sesión.
    }
    await _auth.signOut();
  }

  /// RF-01 paso 14: el dueño terminó (o saltó) el onboarding. Como con
  /// lastLoginAt, no se espera al servidor: la caché local refleja el cambio
  /// al instante (también sin conexión) y Firestore lo sincroniza después.
  void markOnboardingSeen() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    unawaited(
      _firestore
          .collection('users')
          .doc(uid)
          .update({'onboardingVisto': true})
          .catchError((Object _) {}),
    );
  }

  /// Cambio 1: nombre completo y teléfono del dueño ("Completa tu perfil" y
  /// "Editar perfil"). Sin red, el cambio queda en la caché local (la app ya
  /// lo muestra) y Firestore lo envía al reconectar. Lanza
  /// [ProfileUpdateFailure] si el servidor lo rechaza.
  ///
  /// Con [updateCity] también guarda [ciudad] (Cambio 9); null la quita.
  Future<void> updateOwnerProfile({
    required String nombre,
    required String telefono,
    bool updateCity = false,
    PlaceAddress? ciudad,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const ProfileUpdateFailure('Tu sesión terminó. Inicia sesión de nuevo');
    try {
      await _firestore.collection('users').doc(uid).update({
        'nombre': RegistrationValidators.normalizeName(nombre),
        'telefono': telefono.trim(),
        if (updateCity) 'ciudad': ciudad == null ? FieldValue.delete() : AppUser.cityToMap(ciudad),
      }).timeout(_timeout);
    } on TimeoutException {
      // Guardado en el teléfono; se sincroniza solo.
    } on FirebaseException {
      throw const ProfileUpdateFailure('No se pudieron guardar tus datos. Intenta de nuevo');
    }
  }

  /// No se espera la confirmación del servidor: con red inestable el login no
  /// debe quedarse cargando por un dato informativo. Si users/{uid} aún no
  /// existe (usuario nuevo), la escritura falla y se ignora.
  void _touchLastLogin() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    unawaited(
      _firestore
          .collection('users')
          .doc(uid)
          .update({'lastLoginAt': FieldValue.serverTimestamp()})
          .catchError((Object _) {}),
    );
  }
}
