import 'package:flutter/widgets.dart';

/// Shared route observer so [HomeScreen] can detect when a pushed route pops
/// and check pending startup prompts (e.g. minor update sheet).
final RouteObserver<ModalRoute<void>> appRouteObserver =
    RouteObserver<ModalRoute<void>>();
