import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../data/platform/locker_api.dart';

/// 条款确认状态。
///
/// 记录保存在原生侧（和锁定规则在同一个文件里），界面只是它的一个快照：
/// 原生侧的条款版本号一旦升高，[accepted] 就会变成 false，用户需要重新确认。
/// 读取出错时按“未确认”处理——宁可多让人看一遍条款，也不能在没确认的情况下放行。
class TermsController extends ChangeNotifier {
  TermsController(this._api);

  final LockerApi _api;

  bool _accepted = false;
  bool _loaded = false;
  bool _accepting = false;

  bool get accepted => _accepted;

  /// 是否至少查询过一次状态（首次查询前界面显示加载中）。
  bool get loaded => _loaded;

  /// 是否正在提交确认（避免连点）。
  bool get accepting => _accepting;

  Future<void> refresh() async {
    try {
      _accepted = (await _api.getTermsStatus()).accepted;
    } on PlatformException {
      _accepted = false;
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  /// 提交确认；返回是否成功保存。
  Future<bool> accept() async {
    if (_accepting) return _accepted;
    _accepting = true;
    notifyListeners();
    try {
      _accepted = (await _api.acceptTerms()).accepted;
    } on PlatformException {
      _accepted = false;
    } finally {
      _accepting = false;
      notifyListeners();
    }
    return _accepted;
  }
}
