import 'package:get/get.dart';
import 'package:nitnem/models/faq_item.dart';
import 'package:nitnem/services/support_service.dart';

class FaqController extends GetxController {
  FaqController({required SupportService supportService}) : _supportService = supportService;

  final SupportService _supportService;

  final items = <FaqItem>[].obs;
  final isLoading = true.obs;
  final hasError = false.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    isLoading.value = true;
    hasError.value = false;
    try {
      items.value = await _supportService.fetchEnabledFaqs();
    } catch (_) {
      items.clear();
      hasError.value = true;
    } finally {
      isLoading.value = false;
    }
  }
}
