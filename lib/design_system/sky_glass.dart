import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'sky_tokens.dart';

SystemUiOverlayStyle _skySystemBars(BuildContext context) {
  final dark = SkyTokens.dark(context);
  return (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
      .copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      );
}

class SkyBackground extends StatelessWidget {
  const SkyBackground({super.key, required this.child, this.atmosphere = true});
  final Widget child;
  final bool atmosphere;

  @override
  Widget build(BuildContext context) {
    final dark = SkyTokens.dark(context);
    final base = dark ? SkyTokens.darkSurface : SkyTokens.lightSurface;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, .51, 1],
                colors: [
                  atmosphere
                      ? (dark
                            ? const Color(0xff102636)
                            : const Color(0xffeaf4ff))
                      : base,
                  base,
                  base,
                ],
              ),
            ),
            child: atmosphere
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(.82, -.98),
                        radius: .9,
                        colors: [
                          (dark ? SkyTokens.accent : Colors.white).withValues(
                            alpha: dark ? .075 : .6,
                          ),
                          (dark ? SkyTokens.accent : Colors.white).withValues(
                            alpha: 0,
                          ),
                        ],
                      ),
                    ),
                  )
                : null,
          ),
        ),
        child,
      ],
    );
  }
}

class SkyGlassSurface extends StatelessWidget {
  const SkyGlassSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = SkyTokens.card,
    this.floating = false,
    this.tint,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool floating;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final dark = SkyTokens.dark(context);
    final base = tint ?? SkyTokens.glass(context);
    final shape = BorderRadius.circular(radius);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base.withValues(alpha: .91), base.withValues(alpha: .76)],
        ),
        border: Border.all(
          color: (floating && !dark ? Colors.white : SkyTokens.edge(context))
              .withValues(alpha: floating && !dark ? .92 : .47),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : const Color(0xff214b70)).withValues(
              alpha: floating ? .17 : .06,
            ),
            blurRadius: floating ? 22 : 8,
            offset: Offset(0, floating ? 7 : 2),
          ),
        ],
      ),
      child: floating
          ? ClipRRect(
              borderRadius: shape,
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: SkyTokens.blur,
                  sigmaY: SkyTokens.blur,
                ),
                child: panel,
              ),
            )
          : panel,
    );
  }
}

class SkyScaffold extends StatelessWidget {
  const SkyScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.atmosphere = true,
  });
  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final bool atmosphere;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: _skySystemBars(context),
    child: SkyBackground(
      atmosphere: atmosphere,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        body: body,
        bottomNavigationBar: bottomNavigationBar,
        extendBody: bottomNavigationBar != null,
      ),
    ),
  );
}

class SkyAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SkyAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.centerTitle,
    this.height = 60,
  });
  final Widget title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool? centerTitle;
  final double height;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) => AppBar(
    title: title,
    actions: actions,
    centerTitle: centerTitle,
    toolbarHeight: height,
    systemOverlayStyle: _skySystemBars(context),
    leading:
        leading ??
        (ModalRoute.of(context)?.impliesAppBarDismissal == true
            ? Center(
                child: SkyGlassSurface(
                  radius: SkyTokens.pill,
                  child: IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ),
              )
            : null),
    flexibleSpace: ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: SkyTokens.blur,
          sigmaY: SkyTokens.blur,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface.withValues(alpha: .75),
            border: Border(
              bottom: BorderSide(
                color: SkyTokens.edge(context).withValues(alpha: .27),
              ),
            ),
          ),
        ),
      ),
    ),
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
  );
}

class SkyGlassButton extends StatelessWidget {
  const SkyGlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 6)],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    return primary
        ? FilledButton(onPressed: onPressed, child: content)
        : SkyGlassSurface(
            radius: SkyTokens.pill,
            child: TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: content,
            ),
          );
  }
}

class SkyStatus extends StatelessWidget {
  const SkyStatus(this.label, {super.key, this.ready = false});
  final String label;
  final bool ready;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SkyGlassSurface(
      radius: SkyTokens.pill,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: ready
                  ? SkyTokens.success(context)
                  : theme.colorScheme.outline,
              shape: BoxShape.circle,
            ),
            child: const SizedBox.square(dimension: 7),
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: theme.textTheme.labelSmall)),
        ],
      ),
    );
  }
}

class SkyNavigationBar extends StatelessWidget {
  const SkyNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
  });
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 96.0 * destinations.length + 12,
          ),
          child: SkyGlassSurface(
            floating: true,
            radius: SkyTokens.pill,
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                for (var index = 0; index < destinations.length; index++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: selectedIndex == index,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(SkyTokens.pill),
                        onTap: () => onDestinationSelected(index),
                        child: AnimatedContainer(
                          duration: SkyTokens.transition,
                          decoration: BoxDecoration(
                            color: selectedIndex == index
                                ? (SkyTokens.dark(context)
                                      ? scheme.primary.withValues(alpha: .19)
                                      : SkyTokens.mist)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(SkyTokens.pill),
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 3,
                          ),
                          child: IconTheme(
                            data: IconThemeData(
                              size: 22,
                              color: selectedIndex == index
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                selectedIndex == index
                                    ? (destinations[index].selectedIcon ??
                                          destinations[index].icon)
                                    : destinations[index].icon,
                                Text(
                                  destinations[index].label,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: selectedIndex == index
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SkyOrb extends StatelessWidget {
  const SkyOrb(
    this.icon, {
    super.key,
    this.size = 176,
    this.rings = true,
    this.symbol,
  });
  final IconData icon;
  final double size;
  final bool rings;
  final Widget? symbol;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (final (inset, alpha)
                in rings ? [(0.0, .20), (.13, .35), (.26, .55)] : [(0.0, .30)])
              Positioned.fill(
                left: size * inset,
                right: size * inset,
                top: size * inset,
                bottom: size * inset,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.primary.withValues(alpha: .045 + inset * .24),
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: alpha),
                    ),
                  ),
                ),
              ),
            Center(
              child:
                  symbol ?? Icon(icon, size: size * .29, color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class SkyGroupTile extends StatelessWidget {
  const SkyGroupTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 72,
    leading: CircleAvatar(radius: 22, child: Icon(icon, size: 22)),
    title: title,
    subtitle: subtitle,
    trailing: trailing,
    onTap: onTap,
  );
}

class SkyEmptyState extends StatelessWidget {
  const SkyEmptyState(this.message, {super.key, required this.icon});
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => SkyGlassSurface(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        CircleAvatar(child: Icon(icon, size: 20)),
        const SizedBox(width: 12),
        Expanded(child: Text(message)),
      ],
    ),
  );
}

class SkyDialog extends StatelessWidget {
  const SkyDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });
  final Widget title;
  final Widget content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    elevation: 0,
    child: SkyGlassSurface(
      floating: true,
      radius: 28,
      child: AlertDialog(
        title: title,
        content: content,
        actions: actions,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: EdgeInsets.zero,
      ),
    ),
  );
}

class SkyMemberTile extends StatelessWidget {
  const SkyMemberTile({
    super.key,
    required this.name,
    required this.subtitle,
    this.trailing,
    this.blocked = false,
  });
  final String name;
  final String subtitle;
  final Widget? trailing;
  final bool blocked;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 72,
    leading: CircleAvatar(
      radius: 22,
      child: blocked
          ? const Icon(Icons.block)
          : Text(
              name
                  .trim()
                  .split(RegExp(r'\s+'))
                  .take(2)
                  .map(
                    (word) =>
                        word.isEmpty ? '' : word.characters.first.toUpperCase(),
                  )
                  .join(),
              style: Theme.of(context).textTheme.labelLarge,
            ),
    ),
    title: Text(name),
    subtitle: Text(subtitle),
    trailing: trailing,
  );
}
