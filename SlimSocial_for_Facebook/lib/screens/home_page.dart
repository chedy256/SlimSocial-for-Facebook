import 'dart:async';
import 'dart:io';

import 'package:adblocker_webview/adblocker_webview.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_file_plus/open_file_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/providers.dart';
import 'package:slimsocial_for_facebook/screens/messenger_page.dart';
import 'package:slimsocial_for_facebook/screens/settings_page.dart';
import 'package:slimsocial_for_facebook/style/color_schemes.g.dart';
import 'package:slimsocial_for_facebook/utils/css.dart';
import 'package:slimsocial_for_facebook/utils/js.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

class HomePage extends ConsumerStatefulWidget {
  //String? initialUrl;

  const HomePage({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late WebViewController _controller;
  late AdBlockerWebviewController _controllerAdBlocker;

  bool isLoading = false;
  bool isScontentUrl = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
    _controllerAdBlocker = AdBlockerWebviewController.instance
      ..setInternalController(_controller);
    _setupController();
  }

  void _setupController() {
    final homepage = PrefController.getHomePage();
    unawaited(_controller.setJavaScriptMode(JavaScriptMode.unrestricted));
    unawaited(_controller.setBackgroundColor(FacebookColors.darkBlue));
    unawaited(_controller.setUserAgent(PrefController.getUserAgent()));
    unawaited(_controller.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: onNavigationRequest,
        onPageStarted: (url) async {
          setState(() {
            isScontentUrl = Uri.parse(url).host.contains("scontent");
          });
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
    unawaited(_controller.loadRequest(Uri.parse(homepage)));

    if (Platform.isAndroid) {
      final androidController = _controller.platform as AndroidWebViewController;
      unawaited(androidController.setCustomWidgetCallbacks(
        onShowCustomWidget:
            (widget, callback) {
          unawaited(Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => widget,
              fullscreenDialog: true,
            ),
          ));
        },
        onHideCustomWidget: () {
          Navigator.of(context).pop();
        },
      ));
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
    debugPrint("onNavigationRequest: ${request.url}");

    if (uri.scheme != 'http' && uri.scheme != 'https') {
      debugPrint("Ignoring non-http navigation: ${request.url}");
      return NavigationDecision.prevent;
    }

    for (final other in kPermittedHostnamesFb) {
      if (uri.host.endsWith(other)) {
        return NavigationDecision.navigate;
      }
    }

    for (final other in kPermittedHostnamesMessenger) {
      if (uri.host.endsWith(other)) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => MessengerPage(initialUrl: uri.toString()),
          ),
        );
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
        leading: IconButton(
          onPressed: () {
            //_controller?.loadUrl(PrefController.getHomePage());
            ref
                .read(fbWebViewProvider.notifier)
                .updateUrl(PrefController.getHomePage());
          },
          icon: const Icon(Icons.home),
        ),
        centerTitle: true,
        title: GestureDetector(
          child: const Text('SlimSocial'),
          onTap: () => _controller.scrollTo(0, 0),
        ),
        backgroundColor: CustomCss.darkThemeCss.isEnabled()
            ? FacebookColors.darkBlue
            : FacebookColors.official,
        elevation: 0,
        actions: [
          /*  IconButton(
            onPressed: () => _controller?.loadUrl(kMessengerUrl),
            icon: const Icon(Icons.messenger_outlined),
          ),*/
          if (isScontentUrl)
            IconButton(
              onPressed: () async {
                final url = await _controller.currentUrl();
                if (url != null) {
                  showToast("${"downloading".tr()}...");
                  final path = await downloadImage(url);
                  if (path != null) {
                    //showToast("Image saved to {}".tr(args: [path]));
                    await OpenFile.open(path);
                  }
                }
              },
              icon: const Icon(Icons.save),
            ),
           if (isScontentUrl)
             IconButton(
               onPressed: () async {
                 final url = await _controller.currentUrl();
                 if (url != null) {
                   debugPrint("${"sharing".tr()}...");
                   final path = await downloadImage(url);
                   if (path != null) await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
                 }
               },
               icon: const Icon(Icons.ios_share_outlined),
             ),
           if (sp.getBool("enable_messenger") ?? true)
             IconButton(
               onPressed: () async {
                 await Navigator.of(context).push(
                   MaterialPageRoute<void>(
                     builder: (context) => const MessengerPage(),
                   ),
                 );
               },
               icon: Image.asset('assets/icons/ic_messenger.png', height: 22),
             ),
           PopupMenuButton<String>(
              onSelected: (item) async {
                switch (item) {
                  case "share_url":
                    final url = await _controller.currentUrl();
                    if (url != null) {
                      await SharePlus.instance.share(ShareParams(text: url));
                    }
                  case "refresh":
                    await _controller.reload();
                  case "settings":
                    await Navigator.of(context).pushNamed("/settings");
                  case "top":
                    await _controller.scrollTo(0, 0);
                  case "support":
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (context) =>
                            const SettingsPage(productId: "donation_1"),
                      ),
                    );
                  case "reset":
                    await _controller.clearCache();
                    await _controller.clearLocalStorage();
                    _controller = WebViewController();
                    _setupController();
                  default:
                    debugPrint("Unknown menu item: $item");
                }
              },
             itemBuilder: (context) => [

              PopupMenuItem<String>(
                value: "top",
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.vertical_align_top),
                  title: Text("top".tr().capitalize()),
                ),
              ),
              PopupMenuItem<String>(
                value: "refresh",
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.refresh),
                  title: Text("refresh".tr().capitalize()),
                ),
              ),
              PopupMenuItem<String>(
                value: "share_url",
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.share),
                  title: Text("share_url".tr().capitalize()),
                ),
              ),
              PopupMenuItem<String>(
                value: "settings",
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.settings),
                  title: Text("settings".tr().capitalize()),
                ),
              ),
              PopupMenuItem<String>(
                value: "support",
                child: ListTile(
                  iconColor: Colors.red,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.favorite),
                  title: Text("support".tr().capitalize()),
                ),
              ),
              PopupMenuItem<String>(
                value: "reset",
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.restore),
                  title: Text("reset".tr().capitalize()),
                ),
              ),
            ],
          ),
        ],
      ),
      body: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPopReturn, result) async {
          if (didPopReturn) return;

          if (await _controllerAdBlocker.canGoBack()) {
            await _controllerAdBlocker.goBack();

            if (isScontentUrl) {
              //gotta go back twice to leave scontent (facebook bug?)
              await _controllerAdBlocker.goBack();
            }
          }
        },
        child: Stack(
          alignment: AlignmentDirectional.bottomCenter,
          children: [
            AdBlockerWebview(
              shouldBlockAds: true,
              url: Uri.parse(PrefController.getHomePage()),
              adBlockerWebviewController: _controllerAdBlocker,
            ), 
            /*WebViewWidget(
              controller: _controller,
            ),*/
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

  Future<void> injectCss() async {
    var cssList = "";
    for (final css in CustomCss.cssList) {
      if (css.isEnabled()) cssList += css.code;
    }

    //create the function that will be called later
    await _controller.runJavaScript(CustomJs.removeAdsFunc);

    //it's important to remove the \n
    final code = """
                    document.addEventListener("DOMContentLoaded", function() {
                        ${CustomJs.injectCssFunc(CustomCss.removeMessengerDownloadCss.code)}
                        ${CustomJs.injectCssFunc(CustomCss.removeBrowserNotSupportedCss.code)}
                        ${CustomJs.injectCssFunc(cssList)}
                         ${(sp.getBool('hide_ads') ?? true) ? "removeAds();" : ""}
                    });"""
        .replaceAll("\n", " ");
    await _controller.runJavaScript(code);
  }

  Future<void> runJs() async {
    if (sp.getBool('hide_ads') ?? true) {
      //setup the observer to run on page updates
      await _controller.runJavaScript(CustomJs.removeAdsObserver);
    }

    final userCustomJs = PrefController.getUserCustomJs();
    if (userCustomJs?.isNotEmpty ?? false) {
      await _controller.runJavaScript(userCustomJs!);
    }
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
