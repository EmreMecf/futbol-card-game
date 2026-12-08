import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/items/cosmetics/avatar_art.dart';
import '../../../features/items/presentation/viewmodel/items_view_model.dart';
import '../../ui_v21.dart';

Future<void> showAvatarPicker(BuildContext context) async {
  final route = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ChangeNotifierProvider<ItemsViewModel>(
      create: (_) => getIt<ItemsViewModel>()..load(),
      child: const _AvatarPicker(),
    ),
  );
  if (route != null && context.mounted) context.push(route);
}

class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ItemsViewModel>();
    final inventory = vm.inventory;
    final avatars = inventory?.catalog.where((d) => d.cosmeticSlot == 'avatar' && avatarAsset(d.slug) != null).toList()
      ?? <ItemDefinition>[];
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .88,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          decoration: BoxDecoration(
            color: const Color(0xFF2E1675),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: V21Colors.ink, width: 3),
          ),
          child: Column(
            children: [
              Row(children: [
                Expanded(child: Text('AVATAR SEÇ'.tr, style: V21Type.title(25))),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Colors.white)),
              ]),
              Text('5 ücretsiz · 15 premium avatar'.tr, style: V21Type.label(13, color: V21Colors.textMuted)),
              const SizedBox(height: 12),
              if (vm.actionError != null) Text(vm.actionError!, style: V21Type.label(12, color: V21Colors.danger)),
              if (avatars.isEmpty)
                Expanded(child: Center(child: TextButton(
                  onPressed: vm.load,
                  child: Text('Avatarlar yüklenemedi. TEKRAR DENE'.tr),
                )))
              else
                Expanded(
                  child: GridView.builder(
                    itemCount: avatars.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8, childAspectRatio: .74,
                    ),
                    itemBuilder: (context, i) {
                      final d = avatars[i];
                      final free = d.params['free'] == true;
                      final pass = d.params['pass'] == true;
                      final owned = free || inventory!.quantity(d.slug) > 0;
                      final selected = inventory?.isEquipped(d.slug) ?? false;
                      final price = d.sortOrder < 610 ? 100 : 250;
                      return InkWell(
                        key: Key('avatar-select-${d.slug}'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: vm.busySlug != null || selected ? null : () async {
                          if (owned) {
                            await vm.equip(d);
                          } else {
                            Navigator.pop(context, pass ? AppRoutes.season : AppRoutes.store);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF48269C),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: selected ? V21Colors.success : (free ? V21Colors.ink : V21Colors.goldTop), width: 2),
                          ),
                          child: Column(
                            children: [
                              Expanded(child: Stack(alignment: Alignment.center, children: [
                                Image.asset(avatarAsset(d.slug)!, fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const Icon(Icons.account_circle, color: Colors.white, size: 48)),
                                if (!owned) const Positioned(bottom: 0, right: 0, child: Icon(Icons.lock_rounded, color: Colors.white, size: 19)),
                                if (selected) const Positioned(bottom: 0, right: 0, child: Icon(Icons.check_circle, color: V21Colors.success, size: 22)),
                              ])),
                              const SizedBox(height: 4),
                              FittedBox(fit: BoxFit.scaleDown, child: Text(d.name, style: V21Type.label(12))),
                              FittedBox(fit: BoxFit.scaleDown, child: Text(
                                selected ? 'SEÇİLİ'.tr : free ? 'ÜCRETSİZ'.tr : owned ? 'SAHİPSİN'.tr
                                  : pass ? 'PREMIUM PASS' : '{n} elmas'.trArgs({'n': price}),
                                style: V21Type.label(10, color: V21Colors.goldTop),
                              )),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
