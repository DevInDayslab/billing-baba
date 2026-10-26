// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sale_screen_checkout_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(saleScreenCheckoutService)
final saleScreenCheckoutServiceProvider = SaleScreenCheckoutServiceProvider._();

final class SaleScreenCheckoutServiceProvider
    extends
        $FunctionalProvider<
          AsyncValue<SaleScreenCheckoutService>,
          SaleScreenCheckoutService,
          FutureOr<SaleScreenCheckoutService>
        >
    with
        $FutureModifier<SaleScreenCheckoutService>,
        $FutureProvider<SaleScreenCheckoutService> {
  SaleScreenCheckoutServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'saleScreenCheckoutServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$saleScreenCheckoutServiceHash();

  @$internal
  @override
  $FutureProviderElement<SaleScreenCheckoutService> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SaleScreenCheckoutService> create(Ref ref) {
    return saleScreenCheckoutService(ref);
  }
}

String _$saleScreenCheckoutServiceHash() =>
    r'111f507d8a947ae9a41a8fe40365603439e21435';
