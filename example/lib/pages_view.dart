import 'dart:convert';
import 'package:example/dual_media_widget.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_asset_optimizer/media_asset_optimizer.dart';

const logFile = 'media_log.json';

class PagesView extends StatefulWidget {
  const PagesView({super.key});

  @override
  State<PagesView> createState() => _PagesViewState();
}

class _PagesViewState extends State<PagesView> {
  List<ChangedAsset> _changedAssets = [];
  bool _loading = false;
  String _error = '';

  void _initData() async {
    setState(() {
      _loading = true;
    });

    try {
      final json = await rootBundle.loadString('media_log.json');
      if (json.isNotEmpty) {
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
          spacing: 4.0,
          children: [
            Text('media_asset_optimizer example'),
            Row(
              spacing: 6.0,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.arrow_left, size: 12),
                Text(
                  'Swipe to see the next media',
                  style:
                      CupertinoTheme.of(context).textTheme.actionSmallTextStyle,
                ),
                Icon(CupertinoIcons.arrow_right, size: 12),
              ],
            ),
          ],
        ),
      ),
      child:
          _loading
              ? Center(child: CircularProgressIndicator())
              : _error.isNotEmpty
              ? Center(child: Text(_error, textAlign: TextAlign.center))
              : _changedAssets.isEmpty
              ? Center(
                child: Text(
                  'No assets found in the changelog file: media_log.json',
                  textAlign: TextAlign.center,
                ),
              )
              : PageView.builder(
                itemCount: _changedAssets.length,
                itemBuilder: (ctx, i) {
                  final asset = _changedAssets[i];
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(height: 60),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(asset.name),
                            Column(
                              spacing: 2.0,
                              children: [
                                Text(
                                  'Target quality',
                                  style: CupertinoTheme.of(
                                    context,
                                  ).textTheme.actionSmallTextStyle.copyWith(
                                    fontSize: 12,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                Text(
                                  asset.compressionQuality?.toString() ?? '80',
                                  style:
                                      CupertinoTheme.of(
                                        context,
                                      ).textTheme.navTitleTextStyle,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 16),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16.0),
                        decoration: BoxDecoration(
                          color:
                              CupertinoTheme.of(
                                context,
                              ).scaffoldBackgroundColor,
                          boxShadow: List.generate(
                            1,
                            (_) => BoxShadow(
                              color: Colors.black.withAlpha(16),
                              blurRadius: 10,
                              spreadRadius: 10,
                            ),
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: EdgeInsets.all(8.0),
                        child: DualMediaWidget(changedAsset: asset),
                      ),
                      if (asset.name == 'cat-in-grass.mp4')
                        Padding(
                          padding: EdgeInsets.only(top: 16),
                          child: Text(
                            'Video credits: Frank Litschel | Pexels',
                            style: CupertinoTheme.of(context)
                                .textTheme
                                .actionSmallTextStyle
                                .copyWith(fontSize: 12, letterSpacing: 0.4),
                          ),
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
