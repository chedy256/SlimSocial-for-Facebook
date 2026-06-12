import 'dart:async';
import 'dart:io';

import 'package:adblocker_webview/adblocker_webview.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/providers.dart';
import 'package:slimsocial_for_facebook/style/color_schemes.g.dart';
import 'package:slimsocial_for_facebook/utils/css.dart';
import 'package:slimsocial_for_facebook/utils/js.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

class MessengerPage extends ConsumerStatefulWidget {
  const MessengerPage({this.initialUrl, super.key});
  final String? initialUrl;

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<MessengerPage> {
  late WebViewController _controller;
  late AdBlockerWebviewController _controllerAdBlocker;
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
    _controllerAdBlocker = AdBlockerWebviewController.instance
      ..setInternalController(_controller);
    _setupController();
  }

  String get _messengerUrl {
    var homepage = widget.initialUrl ?? kMessengerUrl;
    if (!homepage.startsWith('http')) {
      homepage = '$kMessengerUrl$homepage';
    }
    return homepage;
  }

  void _setupController() {
    unawaited(_controller.setJavaScriptMode(JavaScriptMode.unrestricted));
    unawaited(_controller.setBackgroundColor(FacebookColors.darkBlue));
    unawaited(_controller.setUserAgent(PrefController.getUserAgent()));
    unawaited(_controller.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: onNavigationRequest,
        onPageStarted: (url) async {
          await injectCss();
        },
        onPageFinished: (url) async {
          await runJs();
          if (kDebugMode) debugPrint(url);
        },
        onProgress: (progress) {
          setState(() {
            isLoading = progress < 100;
          });
        },
      ),
    ));
    unawaited(_controller.loadRequest(Uri.parse(_messengerUrl)));

    if (Platform.isAndroid) {
      final androidController = _controller.platform as AndroidWebViewController;
      unawaited(androidController.setOnShowFileSelector(
        (params) async {
          final photosPermission = sp.getBool("photos_permission") ?? false;

          if (photosPermission) {
            final result = await FilePicker.pickFiles();

            if (result != null && result.files.single.path != null) {
              final file = File(result.files.single.path!);
              return [file.uri.toString()];
            }
          } else {
            showToast("check_permission".tr());
          }
          return [];
        },
      ));
      unawaited(androidController.setGeolocationPermissionsPromptCallbacks(
        onShowPrompt: (request) async {
          final gpsPermission = sp.getBool("gps_permission") ?? false;

          if (gpsPermission) {
            final locationPermissionStatus =
                await Permission.locationWhenInUse.request();
            return GeolocationPermissionsResponse(
              allow: locationPermissionStatus == PermissionStatus.granted,
              retain: false,
            );
          } else {
            return const GeolocationPermissionsResponse(
              allow: false,
              retain: false,
            );
          }
        },
        onHidePrompt: () =>
            debugPrint("Geolocation permission prompt hidden"),
      ));
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<NavigationDecision> onNavigationRequest(
    NavigationRequest request,
  ) async {
    final uri = Uri.parse(request.url);

    if (uri.scheme != 'http' && uri.scheme != 'https') {
      debugPrint("Ignoring non-http navigation: ${request.url}");
      return NavigationDecision.prevent;
    }

    for (final other in kPermittedHostnamesMessenger) {
      if (uri.host.endsWith(other)) {
        return NavigationDecision.navigate;
      }
    }

    for (final other in kPermittedHostnamesFb) {
      if (uri.host.endsWith(other)) {
        ref.read(fbWebViewProvider.notifier).updateUrl(request.url);
        Navigator.of(context).pop();
        return NavigationDecision.prevent;
      }
    }

    // open on webview
    debugPrint("Launching external url: ${request.url}");
    await launchInAppUrl(context, request.url);
    return NavigationDecision.prevent;
  }

  @override
  Widget build(BuildContext context) {
    //refresh the page whenever a new state (url) comes
    ref.listen<Uri>(
      fbWebViewProvider,
      (previous, next) async {
        final currentUrl = await _controller.currentUrl();
        if (currentUrl != null) {
          final currentUri = Uri.parse(currentUrl);
          if (currentUri.toString() == next.toString()) {
            debugPrint("refreshing keeping the y index...");
            //if I'm refreshing the page, I need to save the current scroll position
            final position = await _controller.getScrollPosition();
            final x = position.dx;
            final y = position.dy;

            //refresh
            await _controller.reload();

            //go back to the previous location
            if (y > 0 || x > 0) {
              await Future<void>.delayed(const Duration(milliseconds: 1500));
              debugPrint("restoring  $x, $y");
              await _controller.scrollTo(x.toInt(), y.toInt());
            }
            return;
          }
        }

        await _controller.loadRequest(next);
      },
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/icons/ic_messenger.png', height: 22),
            const SizedBox(width: 5),
            const Text('Messenger'),
          ],
        ),
        backgroundColor: CustomCss.darkThemeCss.isEnabled()
            ? FacebookColors.black
            : FacebookColors.official,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPopReturn, result) async {
          if (didPopReturn) return;

          if (await _controllerAdBlocker.canGoBack()) {
            await _controllerAdBlocker.goBack();
            return;
          }
          if (!context.mounted) return;
          Navigator.of(context).pop();
        },
        child: Stack(
          alignment: AlignmentDirectional.bottomCenter,
          children: [
            AdBlockerWebview(
              shouldBlockAds: true,
              url: Uri.parse(_messengerUrl),
              adBlockerWebviewController: _controllerAdBlocker,
            ),
            if (isLoading)
              const LinearProgressIndicator(
                valueColor:
                    AlwaysStoppedAnimation<Color>(FacebookColors.official),
                backgroundColor: Colors.transparent,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> runJs() async {
    final userCustomJs = PrefController.getUserCustomJs();
    if (userCustomJs?.isNotEmpty ?? false) {
      await _controller.runJavaScript(userCustomJs!);
    }
  }

  Future<void> injectCss() async {
    var cssList = "";

    if (CustomCss.darkThemeCss.isEnabled()) {
      cssList += CustomCss.darkThemeMessengerCss.code;
    }

    final userCustomCss = PrefController.getUserCustomCss();
    if (userCustomCss?.isNotEmpty ?? false) cssList += userCustomCss!;

    final code = """
                    document.addEventListener("DOMContentLoaded", function() {
                        ${CustomJs.injectCssFunc(CustomCss.adaptMessengerPageCss.code)}
                        ${CustomJs.injectCssFunc(cssList)}
                    });"""
        .replaceAll("\n", " ");
    await _controller.runJavaScript(code);
  }

/*  JavascriptChannel _setupJavascriptChannel(BuildContext context) {
    return JavascriptChannel(
      name: 'Toaster',
      onMessageReceived: (JavascriptMessage message) {
        // ignore: deprecated_member_use
        debugPrint('Message received: ${message.message}');
      },
    );
  }*/
}
