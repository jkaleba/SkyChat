import 'package:flutter/material.dart';
import 'sky_glass.dart';
import 'sky_tokens.dart';

class SkyMessageBubble extends StatelessWidget {
  const SkyMessageBubble({
    super.key,
    required this.mine,
    required this.failed,
    required this.sender,
    required this.message,
    this.content,
    this.delivery,
  });
  final bool mine;
  final bool failed;
  final String sender;
  final String message;
  final Widget? content;
  final Widget? delivery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fill = failed
        ? scheme.errorContainer
        : mine
        ? (content == null ? scheme.primary : scheme.primaryContainer)
        : scheme.surfaceContainer;
    final foreground = failed
        ? scheme.onErrorContainer
        : mine
        ? (content == null ? scheme.onPrimary : scheme.onPrimaryContainer)
        : scheme.onSurface;
    return LayoutBuilder(
      builder: (context, size) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (size.maxWidth * .87).clamp(0, 420).toDouble(),
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!mine) ...[
                  CircleAvatar(
                    radius: 14,
                    child: Text(
                      sender.trim().isEmpty
                          ? '?'
                          : sender.trim().characters.first.toUpperCase(),
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: mine
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      if (!mine)
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 3),
                          child: Text(
                            sender,
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                      Container(
                        decoration: BoxDecoration(
                          color: fill,
                          border: Border.all(
                            color:
                                (failed ? scheme.error : scheme.outlineVariant)
                                    .withValues(alpha: .35),
                          ),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(20),
                            topRight: const Radius.circular(20),
                            bottomLeft: Radius.circular(mine ? 20 : 8),
                            bottomRight: Radius.circular(mine ? 8 : 20),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: content ??
                            SelectableText(
                              message,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: foreground,
                              ),
                            ),
                      ),
                      if (delivery != null) delivery!,
                    ],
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

class SkyMessageComposer extends StatelessWidget {
  const SkyMessageComposer({
    super.key,
    required this.controller,
    required this.sending,
    required this.onChanged,
    required this.maxLength,
    required this.onSend,
  });
  final TextEditingController controller;
  final bool sending;
  final ValueChanged<String> onChanged;
  final int maxLength;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 5, 16, 14),
      child: SkyGlassSurface(
        floating: true,
        radius: 26,
        padding: const EdgeInsetsDirectional.fromSTEB(16, 3, 5, 3),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: !sending,
                onChanged: onChanged,
                minLines: 1,
                maxLines: 4,
                maxLength: maxLength,
                buildCounter:
                    (
                      context, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) => null,
                decoration: const InputDecoration(
                  labelText: 'Message',
                  hintText: 'SkyChat message',
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            IconButton.filled(
              tooltip: sending ? 'Waiting for host' : 'Send message',
              style: IconButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
              ),
              onPressed: onSend,
              icon: Icon(
                sending ? Icons.hourglass_top : Icons.arrow_upward,
                size: 19,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SkyTextField extends StatelessWidget {
  const SkyTextField({
    super.key,
    required this.label,
    this.hint,
    this.icon,
    required this.onChanged,
  });
  final String label;
  final String? hint;
  final IconData? icon;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(SkyTokens.pill),
      borderSide: BorderSide(
        color: SkyTokens.edge(context).withValues(alpha: .5),
      ),
    );
    return TextField(
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: icon == null ? null : Icon(icon),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
        ),
      ),
    );
  }
}
