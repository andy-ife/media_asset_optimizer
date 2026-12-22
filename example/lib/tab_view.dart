import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

const tabs = ['jpg', 'png', 'mp3', 'wav', 'mp4', 'm4a'];

class TabView extends StatefulWidget {
  const TabView({super.key});

  @override
  State<TabView> createState() => _TabViewState();
}

class _TabViewState extends State<TabView> {
  String _selected = tabs.first;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: Text('media_asset_optimizer example'),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(56.0),
          child: CupertinoSegmentedControl<String>(
            children: {
              for (var cur in tabs)
                cur: Tab(text: cur, selected: cur == _selected),
            },
            onValueChanged: (newValue) {
              setState(() {
                _selected = newValue;
              });
            },
          ),
        ),
      ),
      child: Column(children: [Row()]),
    );
  }
}

class Tab extends StatelessWidget {
  const Tab({super.key, required this.text, required this.selected});

  final String text;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: selected ? Colors.orangeAccent[100] : Colors.white,
      width: double.infinity,
      padding: EdgeInsets.all(8),
      child: Text(text),
    );
  }
}
