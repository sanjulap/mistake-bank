import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/network/api_client.dart';
import 'data/local/app_database.dart';
import 'data/remote/auth_api.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/mistake_repository.dart';
import 'data/repositories/subject_repository.dart';
import 'services/change_bus.dart';
import 'services/connectivity_service.dart';
import 'services/token_storage.dart';
import 'viewmodels/auth_viewmodel.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final database = await AppDatabase.open();
  final tokenStorage = TokenStorage();
  final apiClient = ApiClient(tokenStorage: tokenStorage);
  final authRepository = AuthRepository(
    api: AuthApi(apiClient),
    client: apiClient,
    tokenStorage: tokenStorage,
    database: database,
  );
  final changeBus = ChangeBus();
  final subjectRepository = SubjectRepository(database: database, bus: changeBus);
  final mistakeRepository = MistakeRepository(database: database, bus: changeBus);
  final connectivity = ConnectivityService();
  await connectivity.start();

  runApp(
    MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: database),
        Provider<ApiClient>.value(value: apiClient),
        Provider<AuthRepository>.value(value: authRepository),
        Provider<SubjectRepository>.value(value: subjectRepository),
        Provider<MistakeRepository>.value(value: mistakeRepository),
        ChangeNotifierProvider<ConnectivityService>.value(value: connectivity),
        ChangeNotifierProvider<AuthViewModel>(create: (_) => AuthViewModel(authRepository)..init()),
      ],
      child: const MistakeBankApp(),
    ),
  );
}
