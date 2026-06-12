import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:slimsocial_for_facebook/controllers/fb_controller.dart';

final fbWebViewProvider =
    NotifierProvider<WebViewUriState, Uri>(WebViewUriState.new);
