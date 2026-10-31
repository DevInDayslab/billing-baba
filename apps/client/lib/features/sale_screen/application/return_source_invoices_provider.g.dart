// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'return_source_invoices_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(returnSourceInvoices)
final returnSourceInvoicesProvider = ReturnSourceInvoicesFamily._();

final class ReturnSourceInvoicesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ReturnSourceInvoice>>,
          List<ReturnSourceInvoice>,
          FutureOr<List<ReturnSourceInvoice>>
        >
    with
        $FutureModifier<List<ReturnSourceInvoice>>,
        $FutureProvider<List<ReturnSourceInvoice>> {
  ReturnSourceInvoicesProvider._({
    required ReturnSourceInvoicesFamily super.from,
    required ({String partyId, DateTime? browseDate, String invoiceSearch})
    super.argument,
  }) : super(
         retry: null,
         name: r'returnSourceInvoicesProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$returnSourceInvoicesHash();

  @override
  String toString() {
    return r'returnSourceInvoicesProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<ReturnSourceInvoice>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ReturnSourceInvoice>> create(Ref ref) {
    final argument =
        this.argument
            as ({String partyId, DateTime? browseDate, String invoiceSearch});
    return returnSourceInvoices(
      ref,
      partyId: argument.partyId,
      browseDate: argument.browseDate,
      invoiceSearch: argument.invoiceSearch,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ReturnSourceInvoicesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$returnSourceInvoicesHash() =>
    r'42ca669f1cea0a7f5042a1cf645db74f8d5f782f';

final class ReturnSourceInvoicesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<ReturnSourceInvoice>>,
          ({String partyId, DateTime? browseDate, String invoiceSearch})
        > {
  ReturnSourceInvoicesFamily._()
    : super(
        retry: null,
        name: r'returnSourceInvoicesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  ReturnSourceInvoicesProvider call({
    required String partyId,
    DateTime? browseDate,
    String invoiceSearch = '',
  }) => ReturnSourceInvoicesProvider._(
    argument: (
      partyId: partyId,
      browseDate: browseDate,
      invoiceSearch: invoiceSearch,
    ),
    from: this,
  );

  @override
  String toString() => r'returnSourceInvoicesProvider';
}

@ProviderFor(returnSourcePriorReturns)
final returnSourcePriorReturnsProvider = ReturnSourcePriorReturnsFamily._();

final class ReturnSourcePriorReturnsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<SalesDocumentDto>>,
          List<SalesDocumentDto>,
          FutureOr<List<SalesDocumentDto>>
        >
    with
        $FutureModifier<List<SalesDocumentDto>>,
        $FutureProvider<List<SalesDocumentDto>> {
  ReturnSourcePriorReturnsProvider._({
    required ReturnSourcePriorReturnsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'returnSourcePriorReturnsProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$returnSourcePriorReturnsHash();

  @override
  String toString() {
    return r'returnSourcePriorReturnsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<SalesDocumentDto>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<SalesDocumentDto>> create(Ref ref) {
    final argument = this.argument as String;
    return returnSourcePriorReturns(ref, sourceDocumentId: argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ReturnSourcePriorReturnsProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$returnSourcePriorReturnsHash() =>
    r'74349cde3e24291a53306c9e1db24011a295767b';

final class ReturnSourcePriorReturnsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<SalesDocumentDto>>, String> {
  ReturnSourcePriorReturnsFamily._()
    : super(
        retry: null,
        name: r'returnSourcePriorReturnsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  ReturnSourcePriorReturnsProvider call({required String sourceDocumentId}) =>
      ReturnSourcePriorReturnsProvider._(
        argument: sourceDocumentId,
        from: this,
      );

  @override
  String toString() => r'returnSourcePriorReturnsProvider';
}

@ProviderFor(returnSourceDocument)
final returnSourceDocumentProvider = ReturnSourceDocumentFamily._();

final class ReturnSourceDocumentProvider
    extends
        $FunctionalProvider<
          AsyncValue<SalesDocumentDto?>,
          SalesDocumentDto?,
          FutureOr<SalesDocumentDto?>
        >
    with
        $FutureModifier<SalesDocumentDto?>,
        $FutureProvider<SalesDocumentDto?> {
  ReturnSourceDocumentProvider._({
    required ReturnSourceDocumentFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'returnSourceDocumentProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$returnSourceDocumentHash();

  @override
  String toString() {
    return r'returnSourceDocumentProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<SalesDocumentDto?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SalesDocumentDto?> create(Ref ref) {
    final argument = this.argument as String;
    return returnSourceDocument(ref, documentId: argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ReturnSourceDocumentProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$returnSourceDocumentHash() =>
    r'f13baa9a87cf55f8197fade8318fc79f0e5768ff';

final class ReturnSourceDocumentFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<SalesDocumentDto?>, String> {
  ReturnSourceDocumentFamily._()
    : super(
        retry: null,
        name: r'returnSourceDocumentProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  ReturnSourceDocumentProvider call({required String documentId}) =>
      ReturnSourceDocumentProvider._(argument: documentId, from: this);

  @override
  String toString() => r'returnSourceDocumentProvider';
}
