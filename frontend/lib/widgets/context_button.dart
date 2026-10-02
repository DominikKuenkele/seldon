import 'package:material_ui/material_ui.dart';

class ContextButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool iconOnLeft;
  final BorderRadiusGeometry? borderRadius;
  final double innerPadding;

  const ContextButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.iconOnLeft = true,
    this.borderRadius,
    this.innerPadding = 12,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.only(
            left: iconOnLeft ? 12 : innerPadding,
            right: iconOnLeft ? innerPadding : 12,
            top: 12,
            bottom: 12,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF9F9F9),
            borderRadius: BorderRadius.circular(34),
          ),
          constraints: const BoxConstraints(minHeight: 64),
          child: Row(
            mainAxisAlignment: iconOnLeft
                ? MainAxisAlignment.start
                : MainAxisAlignment.end,
            children: [
              if (iconOnLeft) ...[
                Icon(icon, size: 18, color: Colors.black),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.black,
                    ),
                    overflow: TextOverflow.fade,
                    maxLines: 2,
                  ),
                ),
              ] else ...[
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.black,
                    ),
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.fade,
                    maxLines: 2,
                  ),
                ),
                const SizedBox(width: 10),
                Icon(icon, size: 18, color: Colors.black),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
