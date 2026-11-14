import 'package:flutter_test/flutter_test.dart';
import 'package:locket_note/services/parcel_ocr_parser.dart';

void main() {
  group('ParcelOcrParser — Carrier Auto-Detection Tests (P3)', () {
    test('detects carrier from tracking code prefixes', () {
      expect(ParcelOcrParser.detectCarrier('SPXVN04123456789'), 'Shopee Express');
      expect(ParcelOcrParser.detectCarrier('SPX012345'), 'Shopee Express');
      expect(ParcelOcrParser.detectCarrier('GHN987654321'), 'GHN');
      expect(ParcelOcrParser.detectCarrier('JNT012345678'), 'J&T Express');
      expect(ParcelOcrParser.detectCarrier('JT88888888'), 'J&T Express');
      expect(ParcelOcrParser.detectCarrier('VTP123456789'), 'Viettel Post');
      expect(ParcelOcrParser.detectCarrier('VT999999'), 'Viettel Post');
      expect(ParcelOcrParser.detectCarrier('GHTK123456'), 'GHTK');
      expect(ParcelOcrParser.detectCarrier('S123456789'), 'GHTK');
      expect(ParcelOcrParser.detectCarrier('NJV987654321'), 'Ninja Van');
      expect(ParcelOcrParser.detectCarrier('NINJA12345'), 'Ninja Van');
      expect(ParcelOcrParser.detectCarrier('BST987654'), 'Best Express');
      expect(ParcelOcrParser.detectCarrier('BEST12345'), 'Best Express');
    });

    test('detects carrier from text context when prefix is generic', () {
      expect(ParcelOcrParser.detectCarrier('84012345678', 'Giao Hàng Nhanh Express'), 'GHN');
      expect(ParcelOcrParser.detectCarrier('123456789', 'Giao Hàng Tiết Kiệm'), 'GHTK');
      expect(ParcelOcrParser.detectCarrier('987654321', 'Viettel Post chi nhánh Ba Đình'), 'Viettel Post');
      expect(ParcelOcrParser.detectCarrier('999999', 'Ninja Van Vietnam'), 'Ninja Van');
    });

    test('falls back to Khác for unrecognized carriers', () {
      expect(ParcelOcrParser.detectCarrier('CUSTOM123456'), 'Khác');
      expect(ParcelOcrParser.detectCarrier(''), 'Khác');
      expect(ParcelOcrParser.detectCarrier(null), 'Khác');
    });
  });

  group('ParcelOcrParser — Barcode URL & Tracking Code Extraction Tests (P4)', () {
    test('extracts tracking code from query parameter URLs', () {
      expect(
        ParcelOcrParser.extractTrackingFromBarcode('https://spx.vn/track?billcode=SPXVN04123456789'),
        'SPXVN04123456789',
      );
      expect(
        ParcelOcrParser.extractTrackingFromBarcode('https://ghn.vn/tracking?tracking_number=GHN123456789'),
        'GHN123456789',
      );
      expect(
        ParcelOcrParser.extractTrackingFromBarcode('http://jtexpress.vn/track?code=JNT987654321'),
        'JNT987654321',
      );
    });

    test('extracts tracking code from URL path segments', () {
      expect(
        ParcelOcrParser.extractTrackingFromBarcode('https://tracking.carrier.com/parcels/VTP987654321'),
        'VTP987654321',
      );
    });

    test('extracts bare alphanumeric barcode strings directly', () {
      expect(ParcelOcrParser.extractTrackingFromBarcode('SPXVN04123456789'), 'SPXVN04123456789');
      expect(ParcelOcrParser.extractTrackingFromBarcode('  GHN888999  '), 'GHN888999');
    });

    test('returns null for empty or invalid barcodes', () {
      expect(ParcelOcrParser.extractTrackingFromBarcode(''), isNull);
      expect(ParcelOcrParser.extractTrackingFromBarcode('   '), isNull);
      expect(ParcelOcrParser.extractTrackingFromBarcode('123'), isNull); // Too short
    });
  });

  group('ParcelOcrParser — Amount Parsing Tests (P3, P5)', () {
    test('parses standard Vietnamese currency representations', () {
      expect(ParcelOcrParser.parseAmountVnd('Tổng thanh toán: 150.000 đ'), 150000);
      expect(ParcelOcrParser.parseAmountVnd('Thành tiền: 1.250.000 VND'), 1250000);
      expect(ParcelOcrParser.parseAmountVnd('COD: 350,000 đ'), 350000);
      expect(ParcelOcrParser.parseAmountVnd('Thu hộ: 85.000'), 85000);
    });

    test('parses zero or prepaid amount representations as 0', () {
      expect(ParcelOcrParser.parseAmountVnd('Tiền thu người nhận: 0 đ'), 0);
      expect(ParcelOcrParser.parseAmountVnd('COD: 0 VND'), 0);
      expect(ParcelOcrParser.parseAmountVnd('Không thu tiền'), 0);
      expect(ParcelOcrParser.parseAmountVnd('Đã thanh toán'), 0);
    });
  });

  group('ParcelOcrParser — Synthetic Purchase Screenshot Parsing Tests (P3)', () {
    test('parses Shopee purchase screenshot with prepaid order', () {
      const syntheticShopeeOcr = '''
Chi tiết đơn hàng
Mã đơn hàng: 241114XY7890
Trạng thái: Người bán đang chuẩn bị hàng
Đơn vị vận chuyển: SPX Express
Mã vận đơn: SPXVN04123456789
Địa chỉ nhận hàng
Nguyễn Văn Anh 0987654321
123 Đường Nguyễn Trãi, Phường 2, Quận 5, TP. Hồ Chí Minh
Tên Shop: Anker Flagship Store
Cáp sạc Type-C Anker 100W bện dù
Tổng thanh toán: 0 đ
Đã thanh toán bằng ShopeePay
''';

      final order = ParcelOcrParser.parsePurchaseScreenshot(syntheticShopeeOcr);

      expect(order.trackingCode, 'SPXVN04123456789');
      expect(order.carrier, 'Shopee Express');
      expect(order.orderId, '241114XY7890');
      expect(order.recipientPhone, '0987654321');
      expect(order.recipientName, contains('Nguyễn Văn Anh'));
      expect(order.recipientAddress, contains('Nguyễn Trãi'));
      expect(order.shopName, 'Anker Flagship Store');
      expect(order.amountToPay, 0);
      expect(order.paymentType, 'prepaid');
      expect(order.productNames, contains('Cáp sạc'));
    });

    test('parses TikTok Shop purchase screenshot with COD order', () {
      const syntheticTikTokOcr = '''
Đơn hàng TikTok Shop
Mã đơn: TT987654321
Mã vận đơn: JNT9988776655
Người gửi: Thời Trang GenZ
Người nhận: Trần Thị Bình
0908123456
Số 45 Lê Lợi, Phường Bến Nghé, Quận 1, TP.HCM
Áo khoác gió unisex phong cách Hàn Quốc
Phương thức: Thanh toán khi nhận hàng (COD)
Tổng thanh toán: 220.000 đ
''';

      final order = ParcelOcrParser.parsePurchaseScreenshot(syntheticTikTokOcr);

      expect(order.trackingCode, 'JNT9988776655');
      expect(order.carrier, 'J&T Express');
      expect(order.orderId, 'TT987654321');
      expect(order.recipientPhone, '0908123456');
      expect(order.shopName, 'Thời Trang GenZ');
      expect(order.amountToPay, 220000);
      expect(order.paymentType, 'cod');
    });
  });

  group('ParcelOcrParser — Synthetic Shipping Label Hybrid Parsing Tests (P4)', () {
    test('parses parcel shipping label with QR barcode payload and label text', () {
      const syntheticBarcodes = ['https://spx.vn/track?billcode=SPXVN04123456789'];
      const syntheticLabelText = '''
SPX EXPRESS
Đến: Nguyễn Văn Anh
SĐT: 098****321
Đ/C: Quận 5, TP.HCM
Từ: Anker Official
Mã Shopee: 241114XY7890
Tiền thu người nhận (COD): 0 đ
ĐÃ THANH TOÁN
''';

      final scanned = ParcelOcrParser.parseShippingLabel(
        barcodes: syntheticBarcodes,
        ocrText: syntheticLabelText,
      );

      expect(scanned.trackingCode, 'SPXVN04123456789');
      expect(scanned.carrier, 'Shopee Express');
      expect(scanned.recipientName, 'Nguyễn Văn Anh');
      expect(scanned.recipientPhone, '098****321');
      expect(scanned.amountToPay, 0);
      expect(scanned.shopName, 'Anker Official');
      expect(scanned.orderId, '241114XY7890');
    });
  });
}
