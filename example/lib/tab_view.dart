import 'dart:convert';
import 'dart:io';

import 'package:example/dual_media_widget.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:media_asset_optimizer/media_asset_optimizer.dart';

const logFile = 'media_log.json';

class TabView extends StatefulWidget {
  const TabView({super.key});

  @override
  State<TabView> createState() => _TabViewState();
}

class _TabViewState extends State<TabView> {
  List<ChangedAsset> _changedAssets = [];
  bool _loading = false;
  String _error = '';

  void _initData() {
    setState(() {
      _loading = true;
    });

    try {
      if (File(logFile).existsSync()) {
        final json = File(logFile).readAsStringSync();
        final jsonMap = jsonDecode(json);
        final changed =
            jsonMap['files']
                .map<ChangedAsset>((e) => ChangedAsset.fromJson(e))
                .toList();

        setState(() {
          _changedAssets = changed;
        });
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _initData();
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: Column(
          spacing: 8.0,
          children: [
            Text('media_asset_optimizer example'),
            Text(
              'Swipe to see the next media ➜',
              style: CupertinoTheme.of(context).textTheme.actionSmallTextStyle,
            ),
          ],
        ),
      ),
      child:
          _loading
              ? Center(child: CircularProgressIndicator())
              : _error.isNotEmpty
              ? Center(child: Text(_error))
              : _changedAssets.isEmpty
              ? Center(
                child: Text(
                  'No assets found in the changelog file: media_log.json',
                ),
              )
              : PageView.builder(
                itemCount: _changedAssets.length,
                itemBuilder: (ctx, i) {
                  final asset = _changedAssets[i];
                  return Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(asset.name),
                          Column(
                            children: [
                              Text(
                                'Quality',
                                style:
                                    CupertinoTheme.of(
                                      context,
                                    ).textTheme.actionSmallTextStyle,
                              ),
                              Text(
                                asset.compressionQuality?.toString() ?? '80',
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color:
                              CupertinoTheme.of(
                                context,
                              ).scaffoldBackgroundColor,
                          boxShadow: [
                            BoxShadow(blurRadius: 1, spreadRadius: 1),
                          ],
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: EdgeInsets.all(8.0),
                        child: DualMediaWidget(changedAsset: asset),
                      ),
                    ],
                  );
                },
              ),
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
