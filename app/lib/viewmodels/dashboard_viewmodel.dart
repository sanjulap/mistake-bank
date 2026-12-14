import '../data/models/dashboard_data.dart';
import '../data/models/mistake_query.dart';
import '../data/models/mistake_views.dart';
import '../data/repositories/mistake_repository.dart';
import '../data/repositories/stats_repository.dart';
import 'base_viewmodel.dart';

class DashboardViewModel extends BaseViewModel {
  DashboardViewModel(this._stats, this._mistakes) {
    watch(_stats.changes, load);
  }

  static const int recentLimit = 5;

  final StatsRepository _stats;
  final MistakeRepository _mistakes;

  DashboardData _data = const DashboardData();
  List<MistakeListItem> _recent = const [];
  bool _isLoading = true;

  DashboardData get data => _data;
  List<MistakeListItem> get recent => _recent;
  bool get isLoading => _isLoading;

  Future<void> load() async {
    final results = await Future.wait([_stats.getDashboard(), _mistakes.query(const MistakeQuery())]);
    _data = results[0] as DashboardData;
    _recent = (results[1] as List<MistakeListItem>).take(recentLimit).toList();
    _isLoading = false;
    notifyListeners();
  }
}
