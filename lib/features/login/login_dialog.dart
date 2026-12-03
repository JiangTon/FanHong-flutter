/// 扫码登录弹窗：番茄小说 App 扫码，轮询登录状态。
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../app/navigation.dart';
import '../../data/sources/fanqie/account_api.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/common.dart';

Future<void> showLoginDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (context) => const _LoginDialog(),
  );
}

class _LoginDialog extends StatefulWidget {
  const _LoginDialog();

  @override
  State<_LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<_LoginDialog> {
  String _token = '';
  String _image = '';
  String _status = 'new';
  String? _message;
  bool _loading = true;
  Timer? _poll;
  int _secondsLeft = 0;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _fetch() async {
    _poll?.cancel();
    setState(() {
      _loading = true;
      _message = null;
      _status = 'new';
      _image = '';
    });
    try {
      final qr = await AccountApi.instance.getQrcode();
      if (!mounted) return;
      setState(() {
        _token = qr.token;
        _image = qr.image;
        _secondsLeft = qr.expireSeconds > 0 ? qr.expireSeconds : 300;
        _loading = false;
      });
      _startPoll();
      _startCountdown();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = '$e'.replaceFirst('HttpError: ', '');
      });
    }
  }

  void _startCountdown() {
    Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 0) {
        t.cancel();
        return;
      }
      setState(() => _secondsLeft--);
    });
  }

  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 2200), (t) async {
      if (!mounted || _token.isEmpty) {
        t.cancel();
        return;
      }
      try {
        final res = await AccountApi.instance.checkQrcode(_token);
        if (!mounted) return;
        if (res.status == 'success') {
          t.cancel();
          final rootContext = rootNavigatorKey.currentContext;
          if (mounted) Navigator.of(context).pop();
          if (rootContext != null && rootContext.mounted) {
            showToast(rootContext, '已登录：${res.user?.name ?? '番茄账号'}');
          }
          return;
        }
        setState(() {
          _status = res.status;
          _message = res.message;
        });
        if (res.status == 'expired') t.cancel();
      } catch (_) {}
    });
  }

  String get _hint => switch (_status) {
        'scanned' => '已扫码，请在手机上确认登录',
        'expired' => '二维码已过期，点「刷新」重新获取',
        'error' => _message ?? '登录失败',
        _ => '打开番茄小说 App → 我的 → 扫一扫',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final expired = _status == 'expired';
    return Dialog(
      backgroundColor: c.bgCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
      child: SizedBox(
        width: 380,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 26, 28, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('登录番茄账号', style: serifStyle(size: 19, weight: FontWeight.w600, color: c.textPrimary)),
              const SizedBox(height: 6),
              Text(
                '登录后同步云书架、阅读历史与进度，也能发段评',
                style: TextStyle(fontSize: 11.5, color: c.textSecondary),
              ),
              const SizedBox(height: 20),
              Container(
                width: 196,
                height: 196,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                  boxShadow: c.shadowSm,
                ),
                clipBehavior: Clip.antiAlias,
                child: _loading
                    ? Center(child: CircularProgressIndicator(strokeWidth: 2, color: c.accent))
                    : _image.isEmpty
                        ? Center(child: Text(_message ?? '获取二维码失败', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black54)))
                        : Opacity(
                            opacity: expired ? 0.25 : 1,
                            child: Image.memory(
                              base64Decode(_image.split(',').last),
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            ),
                          ),
              ),
              const SizedBox(height: 14),
              Text(
                _hint,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: _status == 'error' ? c.danger : c.textSecondary),
              ),
              if (_secondsLeft > 0 && _status != 'expired')
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${_secondsLeft}s 后失效', style: TextStyle(fontSize: 10.5, color: c.textSecondary.withValues(alpha: 0.75))),
                ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppButton(label: '刷新二维码', dense: true, icon: Icons.refresh, onPressed: _fetch),
                  const SizedBox(width: 8),
                  AppButton(label: '关闭', dense: true, kind: AppButtonKind.ghost, onPressed: () => Navigator.of(context).pop()),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '本应用不保存你的密码，只保存登录 Cookie',
                style: TextStyle(fontSize: 10, color: c.textSecondary.withValues(alpha: 0.7)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
