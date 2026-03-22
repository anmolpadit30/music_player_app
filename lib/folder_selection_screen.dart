import 'package:flutter/material.dart';

class FolderSelectionScreen extends StatefulWidget {
  final Set<String> allFolders;
  final Set<String> selectedFolders;

  const FolderSelectionScreen({
    super.key,
    required this.allFolders,
    required this.selectedFolders,
  });

  @override
  State<FolderSelectionScreen> createState() =>
      _FolderSelectionScreenState();
}

class _FolderSelectionScreenState extends State<FolderSelectionScreen> {
  late Set<String> selected;

  @override
  void initState() {
    super.initState();
    selected = Set.from(widget.selectedFolders);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Select Folders")),
      body: ListView(
        children: widget.allFolders.map((folder) {
          return CheckboxListTile(
            title: Text(folder),
            value: selected.contains(folder),
            onChanged: (value) {
              setState(() {
                if (value == true) {
                  selected.add(folder);
                } else {
                  selected.remove(folder);
                }
              });
            },
          );
        }).toList(),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.pop(context, selected);
        },
        child: const Icon(Icons.check),
      ),
    );
  }
}