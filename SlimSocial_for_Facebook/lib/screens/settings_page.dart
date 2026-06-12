import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_jailbreak_detection/flutter_jailbreak_detection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:restart_app/restart_app.dart';
import 'package:settings_ui/settings_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:slimsocial_for_facebook/consts.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';
import 'package:slimsocial_for_facebook/main.dart';
import 'package:slimsocial_for_facebook/providers.dart';
import 'package:slimsocial_for_facebook/utils/css.dart';
import 'package:slimsocial_for_facebook/utils/js.dart';
import 'package:slimsocial_for_facebook/utils/utils.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({this.productId, super.key});
  //this is used to make a shortcut for donations
  final String? productId;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  StreamSubscription<List<PurchaseDetails>>? _paymentSubscription;
  bool isDev = false;

  final Map<String, Permission> permissions = const {
    "gps_permission": Permission.locationWhenInUse,
    "camera_permission": Permission.camera,
    "photos_permission": Permission.photos,
  };

  @override
  void initState() {
    unawaited(_updatePermissionsToggle());

    if (!widget.productId.isNullOrEmpty()) {
      unawaited(Future.delayed(const Duration(milliseconds: 1), () {
        unawaited(buildPaymentWidget(widget.productId!));
      }));
    }

    unawaited(_checkDev());

    super.initState();
  }

  Future<void> _checkDev() async {
    final _isDev = await FlutterJailbreakDetection.developerMode;
    setState(() {
      isDev = _isDev;
    });
  }

  @override
  void dispose() {
    unawaited(_paymentSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('settings'.tr().capitalize())),
      body: SettingsList(
        sections: [
          SettingsSection(
            title: Text('SlimSocial'.tr()),
            tiles: <SettingsTile>[
              SettingsTile.navigation(
                leading: const Icon(Icons.privacy_tip),
                title: Text('privacy'.tr().capitalize()),
                description: Text("disclaimer_privacy".tr()),
              ),
            ],
          ),
          SettingsSection(
            title: Text('Facebook'.tr()),
            tiles: <SettingsTile>[
              SettingsTile.switchTile(
                onToggle: (value) {
                  setState(() {
                    unawaited(sp.setBool("enable_messenger", value));
                  });
                },
                initialValue: sp.getBool("enable_messenger") ?? true,
                leading: const Icon(Icons.messenger),
                title: Text('enable_messenger'.tr()),
              ),
              SettingsTile.switchTile(
                onToggle: (value) async {
                  setState(() {});
                  await sp.setBool("hide_ads", value);
                  ref.invalidate(fbWebViewProvider);
                },
                initialValue: sp.getBool("hide_ads") ?? true,
                leading: const Icon(Icons.hide_source),
                title: Text('hide_ads'.tr()),
              ),
              SettingsTile.switchTile(
                onToggle: (value) {
                  setState(() {
                    unawaited(sp.setBool("recent_first", value));
                  });
                  ref
                      .read(fbWebViewProvider.notifier)
                      .updateUrl(PrefController.getHomePage());
                },
                initialValue: sp.getBool("recent_first"),
                leading: const Icon(Icons.rss_feed),
                title: Text('recent_first'.tr()),
              ),
              SettingsTile.switchTile(
                onToggle: (value) {
                  setState(() {
                    unawaited(sp.setBool("use_mbasic", value));
                  });
                  ref
                      .read(fbWebViewProvider.notifier)
                      .updateUrl(PrefController.getHomePage());
                  unawaited(Restart.restartApp());
                },
                initialValue: sp.getBool("use_mbasic") ?? false,
                leading: const Icon(Icons.abc),
                title: Text('use_mbasic'.tr()),
                description: Text('use_mbasic_desc'.tr()),
              ),
            ],
          ),
          SettingsSection(
            title: Text('permissions'.tr().capitalize()),
            tiles: <SettingsTile>[
              SettingsTile.switchTile(
                  onToggle: (value) async {
                    const Permission permission = Permission.locationWhenInUse;

                    await handlePermission(isTurningOn: value, permission: permission);
                    await sp.setBool("gps_permission", value);
                    setState(() {});
                    if (!value) {
                      showToast("rebooting".tr());
                      unawaited(Restart.restartApp());
                    }
                  },
                //fixme bug on sp, I shoudl use the permission handler .isgranted
                initialValue: sp.getBool("gps_permission") ?? false,
                leading: const Icon(Icons.gps_fixed),
                title: Text('gps_permission'.tr()),
              ),
              SettingsTile.switchTile(
                  onToggle: (value) async {
                    final oldVal = value;
                    const permission = Permission.camera;

                    final newVal = await handlePermission(isTurningOn: value, permission: permission);

                    if (oldVal != newVal) {
                      await sp.setBool("camera_permission", newVal);
                      setState(() {});
                      ref.invalidate(fbWebViewProvider);
                    }
                  },
                //fixme bug on sp, I shoudl use the permission handler .isgranted
                initialValue: sp.getBool("camera_permission") ?? false,
                leading: const Icon(Icons.camera_alt),
                title: Text('camera_permission'.tr()),
              ),
              SettingsTile.switchTile(
                  onToggle: (value) async {
                    final oldVal = value;
                    const permission = Permission.photos;

                    final newVal = await handlePermission(isTurningOn: value, permission: permission);

                    if (oldVal != newVal) {
                      await sp.setBool("photo_permission", newVal);
                      setState(() {});
                      ref.invalidate(fbWebViewProvider);
                    }
                  },
                //fixme bug on sp, I shoudl use the permission handler .isgranted
                initialValue: sp.getBool("photo_permission") ?? false,
                leading: const Icon(Icons.photo_camera_back_outlined),
                title: Text('photo_permission'.tr()),
              ),
            ],
          ),
          SettingsSection(
            title: Text('style'.tr().capitalize()),
            tiles: <SettingsTile>[
              SettingsTile.switchTile(
                onToggle: (value) {
                  setState(() {
                    unawaited(sp.setBool(CustomCss.darkThemeCss.key, value));
                  });

                  final newTheme = value ? ThemeMode.dark : ThemeMode.light;
                  SlimSocialApp.of(context).changeTheme(newTheme);
                  ref.invalidate(fbWebViewProvider);
                },
                initialValue: CustomCss.darkThemeCss.isEnabled(),
                title: Text(CustomCss.darkThemeCss.key.tr()),
                leading: const Icon(Icons.format_paint),
              ),
              SettingsTile.switchTile(
                onToggle: (value) {
                  setState(() {
                    unawaited(sp.setBool(CustomCss.fixedBarCss.key, value));
                  });
                  ref.invalidate(fbWebViewProvider);
                },
                initialValue: CustomCss.fixedBarCss.isEnabled(),
                leading: const Icon(Icons.vertical_align_top),
                title: Text(CustomCss.fixedBarCss.key.tr()),
              ),
              SettingsTile.switchTile(
                onToggle: (value) {
                  setState(() {
                    unawaited(sp.setBool(CustomCss.hideStoriesCss.key, value));
                  });
                  ref.invalidate(fbWebViewProvider);
                },
                initialValue: CustomCss.hideStoriesCss.isEnabled(),
                title: Text(CustomCss.hideStoriesCss.key.tr()),
                leading: const Icon(Icons.hide_image),
              ),
              SettingsTile.switchTile(
                onToggle: (value) {
                  setState(() {
                    unawaited(sp.setBool(CustomCss.centerTextPostsCss.key, value));
                  });
                  ref.invalidate(fbWebViewProvider);
                },
                initialValue: CustomCss.centerTextPostsCss.isEnabled(),
                title: Text(CustomCss.centerTextPostsCss.key.tr()),
                leading: const Icon(Icons.format_align_center),
              ),
              SettingsTile.switchTile(
                onToggle: (value) {
                  setState(() {
                    unawaited(sp.setBool(CustomCss.addSpaceBetweenPostsCss.key, value));
                  });
                  ref.invalidate(fbWebViewProvider);
                },
                initialValue: CustomCss.addSpaceBetweenPostsCss.isEnabled(),
                title: Text(CustomCss.addSpaceBetweenPostsCss.key.tr()),
                leading: const Icon(Icons.format_line_spacing),
              ),
            ],
          ),
          SettingsSection(
            title: Text('advanced'.tr().capitalize()),
            tiles: <SettingsTile>[
              SettingsTile.navigation(
                leading: const Icon(Icons.person),
                title: Text('custom_useragent'.tr()),
                trailing: Visibility(
                  visible: sp.getBool("custom_useragent_enabled") ?? false,
                  child: const Icon(Icons.check_circle),
                ),
                onPressed: (context) async {
                  await showTextInputDialog(
                    spKey: "custom_useragent",
                    hint: PrefController.getUserAgent(),
                  );
                  setState(() {});
                },
              ),
              SettingsTile.navigation(
                leading: const Icon(Icons.css),
                title: Text('custom_js'.tr()),
                trailing: Visibility(
                  visible: sp.getBool("custom_js_enabled") ?? false,
                  child: const Icon(Icons.check_circle),
                ),
                onPressed: (context) async {
                  await showTextInputDialog(
                    spKey: "custom_js",
                    hint: CustomJs.exampleJs,
                  );
                  setState(() {});
                },
              ),
              SettingsTile.navigation(
                leading: const Icon(Icons.javascript_sharp),
                title: Text('custom_css'.tr()),
                trailing: Visibility(
                  visible: sp.getBool("custom_css_enabled") ?? false,
                  child: const Icon(Icons.check_circle),
                ),
                onPressed: (context) async {
                  await showTextInputDialog(
                    spKey: "custom_css",
                    hint: '._5rgt._5msi { text-align: center;}',
                  );
                  setState(() {});
                },
              ),
              if (isDev)
                SettingsTile.navigation(
                  enabled: !sp.getString("custom_css").isNullOrEmpty() ||
                      !sp.getString("custom_js").isNullOrEmpty() ||
                      !sp.getString("custom_useragent").isNullOrEmpty(),
                  leading: const Icon(Icons.send_time_extension),
                  title: Text('send_to_dev'.tr()),
                  description: Text('send_to_dev_desc'.tr()),
                  onPressed: (context) => showSendCodeToDev(),
                ),
              SettingsTile.navigation(
                leading: const Icon(Icons.private_connectivity_outlined),
                title: Text('custom_proxy'.tr()),
                trailing: Visibility(
                  visible: sp.getBool("custom_proxy_enabled") ?? false,
                  child: const Icon(Icons.check_circle),
                ),
                onPressed: (context) async {
                  const spKey = "custom_proxy";
                  const spKeyEnabled = "${spKey}_enabled";
                  const spKeyIp = "${spKey}_ip";
                  const spKeyPort = "${spKey}_port";

                  final ip = sp.getString(spKeyIp);
                  final port = sp.getString(spKeyPort);

                  await showProxyDialog();

                  final newIp = sp.getString(spKeyIp);
                  final newPort = sp.getString(spKeyPort);
                  final enabled = sp.getBool(spKeyEnabled) ?? false;

                  if ((ip != newIp || port != newPort) && enabled) {
                    unawaited(Restart.restartApp());
                  }

                  setState(() {});
                },
              ),
            ],
          ),
          SettingsSection(
            title: Text('contribute'.tr().capitalize()),
            tiles: <SettingsTile>[
               SettingsTile.navigation(
                 leading: const Icon(Icons.share),
                 title: Text('shareapp'.tr()),
                   onPressed: (context) async {
                    await SharePlus.instance.share(ShareParams(text: kPlayStoreUrl));
                  },
               ),

              SettingsTile.navigation(
                leading: const Icon(Icons.star),
                title: Text('review5stars_v1'.tr()),
                onPressed: (context) async {
                  final inAppReview = InAppReview.instance;

                  if (await inAppReview.isAvailable()) {
                    await inAppReview.requestReview();
                  }
                },
              ),
              SettingsTile.navigation(
                leading: const Icon(Icons.coffee),
                title: Text('buy_coffee'.tr()),
                onPressed: (context) async {
                  await buildPaymentWidget("donation_2".tr());
                },
              ),
              SettingsTile.navigation(
                leading: const Icon(Icons.local_pizza_outlined),
                title: Text('buy_pizza'.tr()),
                onPressed: (context) async {
                  await buildPaymentWidget("donation_3".tr());
                },
              ),
              /*  SettingsTile.navigation(
                leading: const Icon(Icons.stars),
                title: Text('become_hero'.tr()),
                description: Text('become_hero_desc_v1'.tr()),
                onPressed: (BuildContext context) async {
                  buildPaymentWidget("donation_4");
                },
              ), */
            ],
          ),
          SettingsSection(
            title: Text('the_project'.tr().capitalize()),
            tiles: <SettingsTile>[
              /*  SettingsTile.navigation(
                leading: const Icon(Icons.email),
                title: Text('contactdev'.tr()),
                onPressed: (BuildContext context) async {
                  await buildPaymentWidget("donation_2".tr());
                  launchInAppUrl(context, kTwitterProfileUrl);
                },
              ), */
              SettingsTile.navigation(
                leading: const Icon(Icons.bug_report),
                title: Text('report_issue'.tr()),
                onPressed: (context) =>
                    launchUrl(Uri.parse(kGithubIssuesUrl)),
              ),
              SettingsTile.navigation(
                leading: const Icon(Icons.code),
                title: const Text('GitHub'),
                description: Text('source_code'.tr()),
                onPressed: (context) =>
                    launchInAppUrl(context, kGithubProjectUrl),
              ),
              SettingsTile.navigation(
                leading: const Icon(Icons.perm_device_info),
                title: Text('version'.tr().capitalize()),
                description: Text(packageInfo.version),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<bool> handlePermission({required bool isTurningOn, required Permission permission}) async {
    final status = await permission.status;
    if (isTurningOn) {
      if (status == PermissionStatus.denied ||
          status == PermissionStatus.restricted ||
          status == PermissionStatus.limited) {
        await permission.request();
      } else if (status == PermissionStatus.permanentlyDenied) {
        await openAppSettings();
      }
    } else {
      if (status == PermissionStatus.granted ||
          status == PermissionStatus.provisional) {
        await openAppSettings();
        debugPrint("revoke_permission".tr());
      }
    }
    return permission.status.isGranted;
  }

  Future<void> buildPaymentWidget(String idItem) async {
    //get the product
    final response = await InAppPurchase.instance.queryProductDetails({idItem});
    if (response.notFoundIDs.isNotEmpty) {
      debugPrint("Product not found");
      showToast("error_trylater".tr());
      return;
    }

    //set the listener
    final purchaseUpdated = InAppPurchase.instance.purchaseStream;

    _paymentSubscription ??= purchaseUpdated.listen(
      (purchaseDetailsList) async {
        for (final purchaseDetails in purchaseDetailsList) {
          if (purchaseDetails.status == PurchaseStatus.pending) {
          } else {
            if (purchaseDetails.status == PurchaseStatus.error) {
              showToast("error_trylater".tr());
            } else if (purchaseDetails.status == PurchaseStatus.purchased ||
                purchaseDetails.status == PurchaseStatus.restored) {
              showToast("${"thankyou".tr()} ❤️");
            }
            if (purchaseDetails.pendingCompletePurchase) {
              await InAppPurchase.instance.completePurchase(purchaseDetails);
            }
          }
        }
      },
      onDone: () {
        showToast("${"thankyou".tr()} ❤️");
        debugPrint("Close subscription");
      },
      onError: (Object error) {
        debugPrint("Payment error: $error");
        showToast("error_trylater".tr());
      },
    );

    //show the dialog
    final products = response.productDetails;
    final product = products.first;
    final purchaseParam = PurchaseParam(productDetails: product);
    await InAppPurchase.instance.buyConsumable(purchaseParam: purchaseParam);

    return;
  }

  Future<void> showTextInputDialog({
    required String spKey,
    String? hint,
  }) async {
    final spKeyEnabled = "${spKey}_enabled";

    final _textEditingController = TextEditingController();
    _textEditingController.text = sp.getString(spKey) ?? "";

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          content: StatefulBuilder(
            builder: (context, _setState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('enabled'.tr().capitalize()),
                    value: sp.getBool(spKeyEnabled) ?? false,
                    onChanged: (value) {
                      _setState(() {
                        unawaited(sp.setBool(spKeyEnabled, value));
                      });
                      if (value) {
                        showToast("default value will be overwritten".tr());
                      }
                    },
                  ),
                  TextField(
                    minLines: 4,
                    maxLines: 10,
                    controller: _textEditingController,
                    decoration: InputDecoration(hintText: hint),
                  ),
                ],
              );
            },
          ),
          actions: <Widget>[
            TextButton(
              child: Text('delete'.tr().capitalize()),
              onPressed: () {
                unawaited(sp.remove(spKey));
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('cancel'.tr().capitalize()),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('save'.tr().capitalize()),
              onPressed: () {
                setState(() {
                  unawaited(sp.setString(spKey, _textEditingController.text.trim()));
                });
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void showSendCodeToDev() {
    var sendCss = true;
    var sendJs = true;
    var sendUserAgent = true;

    unawaited(showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          content: StatefulBuilder(
            builder: (context, _setState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('send_useragent'.tr()),
                    value: sendUserAgent,
                    onChanged: (value) {
                      _setState(() => sendUserAgent = value);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('send_css'.tr()),
                    value: sendCss,
                    onChanged: (value) {
                      _setState(() => sendCss = value);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('send_js'.tr()),
                    value: sendJs,
                    onChanged: (value) {
                      _setState(() => sendJs = value);
                    },
                  ),
                ],
              );
            },
          ),
          actions: <Widget>[
            TextButton(
              child: Text('cancel'.tr()),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('compose email'.tr()),
              onPressed: () {
                String myCss;
                String myJs;
                String myUserAgent;
                myCss = myJs = myUserAgent = "";

                if (sendCss) {
                  myCss = Uri.encodeFull(sp.getString("custom_css") ?? "");
                }

                if (sendJs) {
                  myJs = Uri.encodeFull(sp.getString("custom_js") ?? "");
                }

                if (sendUserAgent) {
                  myUserAgent =
                      Uri.encodeFull(sp.getString("custom_useragent") ?? "");
                }

                final link =
                    "mailto:$kDevEmail?subject=SlimSocial%3A%20new%20code%20suggestion&body=Hi%20Leo%2C%0A%0Athis%20code%20is%20good%20for%20these%20reasons%3A%0A-%20...%0A-%20...%0A%0AMy%20CSS%3A%20%0A$myCss%0A%0A-----%0A%0AMy%20js%3A%20%0A$myJs%0A%0A---%0A%0AMy%20user%20agent%3A%20%0A$myUserAgent%0A";

                unawaited(launchUrl(Uri.parse(link)));
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    ));
  }

  Future<void> _updatePermissionsToggle() async {
    for (final entry in permissions.entries) {
      final permission = entry.value;
      final spKey = entry.key;

      final permissionValue = await permission.isGranted;
      await sp.setBool(spKey, permissionValue);
      setState(() {});
    }
  }

  Future<void> showProxyDialog() async {
    const spKey = "custom_proxy";
    const spKeyEnabled = "${spKey}_enabled";
    const spKeyIp = "${spKey}_ip";
    const spKeyPort = "${spKey}_port";

    final _ipController = TextEditingController();
    _ipController.text = sp.getString(spKeyIp) ?? "";
    final _portController = TextEditingController();
    _portController.text = sp.getString(spKeyPort) ?? "";

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          content: StatefulBuilder(
            builder: (context, _setState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('enabled'.tr().capitalize()),
                    value: sp.getBool(spKeyEnabled) ?? false,
                    onChanged: (value) {
                      _setState(() {
                        unawaited(sp.setBool(spKeyEnabled, value));
                      });
                      if (value) {
                        showToast("default value will be overwritten".tr());
                      }
                    },
                  ),
                  Row(
                    children: [
                      Flexible(
                        flex: 4,
                        child: TextField(
                          minLines: 1,
                          controller: _ipController,
                          decoration:
                              const InputDecoration(hintText: "localhost"),
                        ),
                      ),
                      const Text(" : "),
                      Flexible(
                        flex: 2,
                        child: TextField(
                          minLines: 1,
                          controller: _portController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(hintText: "8888"),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          actions: <Widget>[
            TextButton(
              child: Text('delete'.tr().capitalize()),
              onPressed: () {
                unawaited(sp.remove(spKey));
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('cancel'.tr().capitalize()),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('save'.tr().capitalize()),
              onPressed: () {
                final port = _portController.text.trim();
                final ip = _ipController.text.trim();

                if (port.isNullOrEmpty() || port.isNullOrEmpty()) {
                  Navigator.of(context).pop();
                  return;
                }

                setState(() {
                  unawaited(sp.setString(spKeyPort, port));
                  unawaited(sp.setString(spKeyIp, ip));
                });

                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }
}
