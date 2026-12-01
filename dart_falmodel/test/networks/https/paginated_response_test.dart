import 'package:dart_falmodel/src/src.dart';
import 'package:test/test.dart';

void main() {
  test('isLastPage is true when the result set is empty', () {
    const response = PaginatedResponse<int>(
      page: 1,
      pageSize: 20,
      totalItems: 0,
      totalPages: 0,
    );

    expect(response.hasNextPage, isFalse);
    expect(response.isLastPage, isTrue);
  });
}
