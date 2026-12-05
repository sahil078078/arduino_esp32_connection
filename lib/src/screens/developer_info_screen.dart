import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../commons/btn/custom_back_btn.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/btn/custom_icon_btn.dart';
import '../constants/developer_profile.dart';
import '../helper/app_text_style.dart';
import '../helper/app_url.dart';
import '../theme/app_colors.dart';

class DeveloperInfoScreen extends StatelessWidget {
  const DeveloperInfoScreen({super.key});

  static const _links = [
    (
      title: 'GitHub',
      label: 'sahil078078',
      url: DeveloperProfile.github,
      icon: Icons.code_rounded,
      color: null,
    ),
    (
      title: 'Stack Overflow',
      label: 'sahil-prajapati',
      url: DeveloperProfile.stackOverflow,
      icon: Icons.layers_rounded,
      color: Color(0xFFAB540B),
    ),
    (
      title: 'Quora',
      label: 'Sahil-Prajapati-19',
      url: DeveloperProfile.quora,
      icon: Icons.question_answer_outlined,
      color: Color(0xFFB92B27),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: 'Back',
          child: CustomBackBtn(onTap: () => Navigator.of(context).maybePop()),
        ),
        title: const Text('Developer profile'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _ProfileCard(),
                        const SizedBox(height: 24),
                        Text(
                          'Developer links',
                          style: AppTextStyle.semiBold.copyWith(fontSize: 15),
                        ),
                        const SizedBox(height: 8),
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (final (index, link) in _links.indexed) ...[
                                if (index != 0) const Divider(height: 1),
                                ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 4,
                                  ),
                                  leading: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color:
                                          (link.color ??
                                                  AppColors.of(
                                                    context,
                                                  ).primaryText)
                                              .withAlpha(22),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(9),
                                      child: Icon(
                                        link.icon,
                                        size: 20,
                                        color:
                                            link.color ??
                                            AppColors.of(context).primaryText,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    link.title,
                                    style: AppTextStyle.semiBold.copyWith(
                                      fontSize: 14,
                                    ),
                                  ),
                                  subtitle: Text(
                                    link.label,
                                    style: AppTextStyle.regular.copyWith(
                                      fontSize: 12,
                                      color: AppColors.of(
                                        context,
                                      ).secondaryText,
                                    ),
                                  ),
                                  trailing: Icon(
                                    Icons.open_in_new_rounded,
                                    size: 17,
                                    color: AppColors.of(context).secondaryText,
                                  ),
                                  onTap: () => AppUrl.urlLaunch(url: link.url),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard();

  Future<void> _copyEmail(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: DeveloperProfile.email));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Email address copied')));
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.of(context).lightOrange,
                  AppColors.of(context).subtleOrange,
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 22),
              child: Column(
                children: [
                  const DeveloperAvatar(size: 76),
                  const SizedBox(height: 14),
                  Text(
                    DeveloperProfile.name,
                    textAlign: TextAlign.center,
                    style: AppTextStyle.bold.copyWith(
                      fontSize: 24,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    DeveloperProfile.role,
                    textAlign: TextAlign.center,
                    style: AppTextStyle.medium.copyWith(
                      fontSize: 13,
                      color: AppColors.of(context).secondaryText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Creator of the Arduino & ESP32 Controller',
                  style: AppTextStyle.regular.copyWith(
                    fontSize: 13,
                    color: AppColors.of(context).secondaryText,
                  ),
                ),
                const SizedBox(height: 12),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.of(context).appBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.of(context).border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
                    child: Row(
                      children: [
                        Icon(
                          Icons.mail_outline_rounded,
                          size: 19,
                          color: AppColors.of(context).secondaryText,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: SelectableText(
                            DeveloperProfile.email,
                            style: AppTextStyle.medium.copyWith(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Tooltip(
                          message: 'Copy email address',
                          child: CustomIconBtn(
                            bgColor: Colors.transparent,
                            svg: const Icon(Icons.copy_rounded, size: 19),
                            onTap: () => _copyEmail(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                CustomBtn(
                  text: 'Send email',
                  height: 46,
                  radius: 10,
                  prefix: const Icon(Icons.send_outlined, size: 17),
                  onTap: () => AppUrl.mail(
                    email: DeveloperProfile.email,
                    subject: 'Arduino and ESP32 Controller',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DeveloperAvatar extends StatelessWidget {
  final double size;

  const DeveloperAvatar({super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.of(context).cardBackground,
          border: Border.all(color: AppColors.primaryOrange.withAlpha(115)),
          borderRadius: BorderRadius.circular(size * .28),
        ),
        child: Text(
          DeveloperProfile.initials,
          textScaler: TextScaler.noScaling,
          style: AppTextStyle.bold.copyWith(
            color: AppColors.primaryOrange,
            fontSize: size * .35,
            letterSpacing: -1,
            height: 1,
          ),
        ),
      ),
    );
  }
}
