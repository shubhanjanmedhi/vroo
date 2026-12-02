// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';

/// What a rider still needs before a first ride, each with its reason (spec 6.1). Nothing once every item is done.
class FirstRideCard extends StatelessWidget {
  const FirstRideCard({
    super.key,
    required this.hasName,
    required this.hasGroup,
    required this.hasPath,
    required this.android,
    required this.backgroundAllowed,
    required this.onAllowBackground,
  });

  final bool hasName, hasGroup;

  /// A box set up, or a relay server typed.
  final bool hasPath;

  /// On Android, whether Vroo may run in the background (no battery optimization).
  final bool android, backgroundAllowed;
  final VoidCallback onAllowBackground;

  @override
  Widget build(BuildContext context) {
    final items = [
      if (!hasName) ('Type your name', 'Others hear it in the helmet.', null),
      if (!hasGroup) ('Start or join a group', 'Everyone in the group hears each other.', null),
      if (!hasPath) ('Set up a box, or type a relay server', 'So your voice can reach the others.', null),
      if (android && !backgroundAllowed)
        ('Let Vroo run in the background', 'So the ride keeps going with the screen off.', onAllowBackground),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text('Before your first ride', style: Theme.of(context).textTheme.titleMedium),
        ),
        for (final (title, reason, action) in items)
          ListTile(
            leading: const Icon(Icons.radio_button_unchecked),
            title: Text(title),
            subtitle: Text(reason),
            trailing: action == null ? null : TextButton(onPressed: action, child: const Text('Allow')),
          ),
      ]),
    );
  }
}
