import SwiftUI
import PhotosUI

/// 買いたい商品を探す画面。商品名を入れるか、写真をAIに見せて、各サイトの検索ページを開く
struct BuyerSearchView: View {
    let condition: BuyerCondition

    @State private var image: UIImage?
    @State private var productName = ""
    @State private var barcode = ""
    @State private var ocrText = ""
    @State private var prices: AIPrices?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showCamera = false
    @FocusState private var editingName: Bool

    private let gold = Color(red: 255 / 255, green: 214 / 255, blue: 67 / 255)
    private let silver = Color(red: 226 / 255, green: 237 / 255, blue: 249 / 255)

    private var term: String {
        let name = productName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? barcode : name
    }

    private var isNew: Bool { condition == .new }

    var body: some View {
        ZStack {
            PremiumAppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(isNew ? "新品をAmazon・楽天で探す" : "中古をフリマで探す")
                        .font(.title2.bold()).foregroundStyle(.white)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("商品名・型番").font(.headline).foregroundStyle(.white)
                        TextField("例：iPad 第8世代 128GB", text: $productName)
                            .textInputAutocapitalization(.never)
                            .focused($editingName)
                            .submitLabel(.done)
                            .padding(13)
                            .background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                        if !barcode.isEmpty {
                            Text("バーコード：\(barcode)").font(.caption).foregroundStyle(silver)
                        }
                        priceHint
                        if isNew {
                            link("Amazonで探す", source: "Amazon", url: SiteSearch.amazon(term + " 新品"))
                            link("楽天市場で探す", source: "楽天市場", url: SiteSearch.rakuten(term + " 新品"))
                        } else {
                            link("メルカリで探す", source: "メルカリ", url: SiteSearch.mercari(term))
                            link("Yahoo!フリマで探す", source: "Yahoo!", url: SiteSearch.yahoo(term))
                            link("楽天ラクマで探す", source: "ラクマ", url: SiteSearch.rakuma(term))
                        }
                        Text("検索した状態でサイトが開きます。値段、状態、送料は、サイトで確かめてください。")
                            .font(.caption).foregroundStyle(silver)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(15)
                    .background(Color(red: 63 / 255, green: 55 / 255, blue: 35 / 255),
                                in: RoundedRectangle(cornerRadius: 16))

                    Text("商品名が分からないときは、写真をAIに見せて聞けます")
                        .font(.headline).foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxWidth: .infinity).frame(height: 160)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    }
                    HStack(spacing: 10) {
                        Button { showCamera = true } label: {
                            Label(image == nil ? "写真を撮る" : "撮り直す", systemImage: "camera.fill")
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(gold, in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(.black)
                        }
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Label("写真を選ぶ", systemImage: "photo.fill")
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(silver.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(.white)
                        }
                    }
                    .font(.subheadline.bold()).buttonStyle(.plain)

                    if image != nil {
                        AskAICard(
                            image: image, productName: productName, barcode: barcode,
                            ocrText: ocrText, hasAnswer: prices != nil
                        ) { answer in
                            if !answer.name.isEmpty { productName = answer.name }
                            prices = answer.prices
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle(isNew ? "新品を探す" : "中古を探す")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: selectedPhoto) { item in
            Task {
                guard let item,
                      let data = try? await item.loadTransferable(type: Data.self),
                      let photo = UIImage(data: data) else { return }
                selectedPhoto = nil
                await usePhoto(photo)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(onImage: { photo in
                showCamera = false
                Task { await usePhoto(photo) }
            }, onCancel: { showCamera = false })
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var priceHint: some View {
        if isNew, let new = prices?.new {
            Text("AIが答えた新品の目安：\(new.formatted())円").font(.subheadline.bold()).foregroundStyle(gold)
        } else if !isNew, let band = prices?.mercari ?? prices?.yahoo ?? prices?.rakuma {
            Text("AIが答えた中古の目安：\(band.low.formatted())〜\(band.high.formatted())円")
                .font(.subheadline.bold()).foregroundStyle(gold)
        }
    }

    @MainActor
    private func usePhoto(_ photo: UIImage) async {
        image = photo
        productName = ""
        barcode = ""
        ocrText = ""
        prices = nil
        let local = await LocalProductRecognizer.recognize(image: photo)
        guard image === photo else { return }
        barcode = local.barcode
        ocrText = local.text
    }

    private func link(_ label: String, source: String, url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                BuyerSourceMark(source: source)
                Text(label).font(.headline)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
            }
            .padding(12)
            .background(silver, in: RoundedRectangle(cornerRadius: 12))
            .foregroundStyle(.black)
        }
        .buttonStyle(.plain)
        .disabled(term.isEmpty)
        .opacity(term.isEmpty ? 0.5 : 1)
    }
}
