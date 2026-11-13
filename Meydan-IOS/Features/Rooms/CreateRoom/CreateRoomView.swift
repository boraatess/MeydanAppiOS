import SwiftUI
import PhotosUI

struct EditRoomData: Hashable {
    let roomId: String
    let title: String
    let date: Date
    let categoryId: String?
    let categoryName: String?
    let imageURL: String
}

enum CreateRoomMode: Hashable {
    case create
    case edit(EditRoomData)

    var isEditing: Bool {
        if case .edit = self { return true }
        return false
    }

    var headerTitle: String {
        isEditing ? "Sohbet Odasını Düzenle" : "Sohbet Odası Oluştur"
    }

    var buttonTitle: String {
        isEditing ? "Değişiklikleri Kaydet" : "Yayını Planla"
    }

    var initialTitle: String {
        guard case .edit(let data) = self else { return "" }
        return data.title
    }

    var initialDate: Date {
        guard case .edit(let data) = self else { return Date() }
        return data.date
    }

    var initialCategoryValue: String {
        guard case .edit(let data) = self else { return "" }
        return data.categoryName?.isEmpty == false ? data.categoryName! : data.categoryId ?? ""
    }

    var initialImageURL: String {
        guard case .edit(let data) = self else { return "" }
        return data.imageURL
    }
}

struct CreateRoomView: View {
    let mode: CreateRoomMode
    let onBack: () -> Void

    @StateObject private var viewModel: CreateRoomViewModel

    @State private var title: String
    @State private var selectedDate: Date
    @State private var categoryText: String
    @State private var existingImageURL: String
    @State private var didRemoveExistingImage = false
    
    // UI State
    @State private var showPhotoOptions = false
    @State private var selectedImage: UIImage? = nil
    @State private var showImagePicker = false
    @State private var showStockImagePicker = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var cropSource: RoomCropSource?
    @State private var selectedPortraitImage: UIImage?
    @State private var isLoadingPhoto = false
    @State private var showDatePicker = false
    @State private var showTimePicker = false
    @State private var showCategoryPicker = false

    init(mode: CreateRoomMode = .create, onBack: @escaping () -> Void) {
        self.mode = mode
        self.onBack = onBack
        _viewModel = StateObject(wrappedValue: CreateRoomViewModel())
        _title = State(initialValue: String(mode.initialTitle.prefix(CreateRoomViewModel.titleCharacterLimit)))
        _selectedDate = State(initialValue: mode.initialDate)
        _categoryText = State(initialValue: mode.initialCategoryValue)
        _existingImageURL = State(initialValue: mode.initialImageURL)
    }

    var body: some View {
        ZStack {
            Color(hex: "#121212").ignoresSafeArea()

            VStack(spacing: 0) {
                header

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        photoSection
                        if isLoadingPhoto {
                            ProgressView("Görsel yükleniyor…")
                                .tint(.white)
                                .foregroundColor(.white)
                        }
                        
                        // Inputs
                        VStack(spacing: 12) {
                            VStack(alignment: .trailing, spacing: 6) {
                                customTextField(placeholder: "Yayın Başlığı Yazınız", text: titleBinding)
                                Text("\(title.count)/\(CreateRoomViewModel.titleCharacterLimit)")
                                    .font(.manrope(.regular, size: 12))
                                    .foregroundColor(title.count == CreateRoomViewModel.titleCharacterLimit ? Color(hex: "#FF5C5C") : .white.opacity(0.55))
                                    .accessibilityLabel("\(title.count) / \(CreateRoomViewModel.titleCharacterLimit) karakter")
                            }
                            
                            customSelectField(placeholder: "Tarih-Saat Belirleyiniz", value: formattedDateTime) {
                                withAnimation { showDatePicker = true }
                            }
                            
                            customSelectField(placeholder: "Kategori Seçiniz", value: categoryText) {
                                withAnimation { showCategoryPicker = true }
                            }
                        }

                        Spacer().frame(height: 10)

                        Button {
                            Task {
                                let didSave: Bool
                                switch mode {
                                case .create:
                                    didSave = await viewModel.createRoom(
                                        title: title,
                                        date: selectedDate,
                                        categoryName: categoryText,
                                        selectedImage: selectedImage,
                                        portraitImage: selectedPortraitImage
                                    )
                                case .edit(let data):
                                    didSave = await viewModel.updateRoom(
                                        id: data.roomId,
                                        title: title,
                                        date: selectedDate,
                                        categoryName: categoryText,
                                        selectedImage: selectedImage,
                                        existingImageURL: selectedImage == nil && !didRemoveExistingImage ? existingImageURL : nil,
                                        portraitImage: selectedPortraitImage
                                    )
                                }

                                if didSave {
                                    onBack()
                                }
                            }
                        } label: {
                            if viewModel.isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 56)
                                    .background(Color(hex: "#2C2C2C"))
                                    .cornerRadius(18)
                            } else {
                                Text(mode.buttonTitle)
                                    .font(.manrope(.bold, size: 18))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 56)
                                    .background(mode.isEditing ? Color(hex: "#FF5C5C") : Color(hex: "#2C2C2C"))
                                    .cornerRadius(18)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isLoading || isLoadingPhoto)

                        if let errorMessage = viewModel.errorMessage, !errorMessage.isEmpty {
                            Text(errorMessage)
                                .font(.manrope(.medium, size: 14))
                                .foregroundColor(Color(hex: "#FF5C5C"))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
                    .padding(.bottom, 40)
                }
            }

            // Overlays
            if showPhotoOptions {
                photoOptionsPopup
            }
            
            if showDatePicker {
                DatePickerPopup(selectedDate: $selectedDate) {
                    withAnimation {
                        showDatePicker = false
                        showTimePicker = true
                    }
                }
                .transition(.opacity)
            }
            
            if showTimePicker {
                TimePickerPopup(selectedDate: $selectedDate) {
                    withAnimation { showTimePicker = false }
                }
                .transition(.opacity)
            }
            if showCategoryPicker {
                CategoryPickerPopup(
                    hobbies: viewModel.hobbies,
                    selectedCategory: $categoryText,
                    onDismiss: { withAnimation { showCategoryPicker = false } }
                )
                .transition(.opacity)
            }
        }
        .fullScreenCover(isPresented: $showStockImagePicker) {
            StockImagePickerView { image in
                selectedImage = image
                selectedPortraitImage = nil
                didRemoveExistingImage = true
                viewModel.errorMessage = nil
            }
        }
        .photosPicker(isPresented: $showImagePicker, selection: $selectedPhotoItem, matching: .images)
        .task(id: selectedPhotoItem) {
            guard let item = selectedPhotoItem else { return }
            isLoadingPhoto = true
            defer { isLoadingPhoto = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
                    throw NetworkError.serverError(message: "Görsel açılamadı. Lütfen başka bir fotoğraf seçin.")
                }
                guard !Task.isCancelled else { return }
                cropSource = RoomCropSource(image: image)
            } catch {
                guard !Task.isCancelled else { return }
                viewModel.errorMessage = "Görsel yüklenemedi. Lütfen tekrar deneyin."
            }
        }
        .fullScreenCover(item: $cropSource, onDismiss: { selectedPhotoItem = nil }) { source in
            RoomImageCropView(image: source.image, onCancel: {
                cropSource = nil
            }, onComplete: { crops in
                selectedImage = crops.landscape
                selectedPortraitImage = crops.portrait
                didRemoveExistingImage = true
                viewModel.errorMessage = nil
                cropSource = nil
            })
        }
        .preferredColorScheme(.dark)
        .onAppear {
            viewModel.fetchHobbies()
        }
        .onReceive(viewModel.$hobbies) { hobbies in
            resolveInitialCategoryNameIfNeeded(with: hobbies)
        }
    }

    private var formattedDateTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMMM yyyy, HH:mm"
        formatter.locale = Locale(identifier: "tr_TR")
        return formatter.string(from: selectedDate)
    }

    private var header: some View {
        HStack(spacing: 16) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 50, height: 50)
                    .background(Color(hex: "#1B1B1B"))
                    .cornerRadius(14)
            }
            .buttonStyle(.plain)

            Text(mode.headerTitle)
                .font(.manrope(.bold, size: 20))
                .foregroundColor(.white)

            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 12)
    }

    private var photoSection: some View {
        Group {
            if let image = selectedImage {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(3 / 2, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .frame(height: 150)
                        .cornerRadius(22)
                        .clipped()
                        .onTapGesture { showPhotoOptions = true }
                        .accessibilityLabel("Ana sayfa ve profil görseli")
                        .accessibilityAddTraits(.isButton)
                    
                    Button {
                        selectedImage = nil
                        selectedPortraitImage = nil
                        didRemoveExistingImage = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(.white.opacity(0.8))
                            .padding(12)
                    }
                }
            } else if !existingImageURL.isEmpty && !didRemoveExistingImage {
                ZStack(alignment: .topTrailing) {
                    ReliableAsyncImage(url: URL(string: existingImageURL)) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(3 / 2, contentMode: .fit)
                        default:
                            ZStack {
                                Color(hex: "#1B1B1B")
                                Image(systemName: "photo")
                                    .font(.system(size: 34))
                                    .foregroundColor(.white.opacity(0.45))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .cornerRadius(22)
                    .clipped()
                    .onTapGesture {
                        withAnimation { showPhotoOptions = true }
                    }

                    Button {
                        didRemoveExistingImage = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(.white.opacity(0.8))
                            .padding(12)
                    }
                }
            } else {
                Button {
                    withAnimation { showPhotoOptions = true }
                } label: {
                    VStack(spacing: 14) {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 44))
                            .foregroundColor(.white)
                        Text("Fotoğraf Ekle")
                            .font(.manrope(.medium, size: 16))
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .background(Color(hex: "#1B1B1B"))
                    .cornerRadius(22)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 32)
        
    }

    private func resolveInitialCategoryNameIfNeeded(with hobbies: [Hobby]) {
        guard case .edit(let data) = mode,
              let categoryId = data.categoryId,
              !categoryId.isEmpty,
              categoryText == categoryId,
              let categoryName = hobbies.first(where: { $0._id == categoryId })?.name else {
            return
        }

        categoryText = categoryName
    }

    private func customTextField(placeholder: String, text: Binding<String>) -> some View {
        ZStack(alignment: .leading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder).foregroundColor(.white.opacity(0.6))
            }
            TextField("", text: text)
                .foregroundColor(.white)
        }
        .font(.manrope(.medium, size: 16))
        .padding(.horizontal, 20)
        .frame(height: 56)
        .background(Color(hex: "#1B1B1B"))
        .cornerRadius(18)
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { title },
            set: { title = String($0.prefix(CreateRoomViewModel.titleCharacterLimit)) }
        )
    }

    private func customSelectField(placeholder: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(value.isEmpty ? placeholder : value)
                    .font(.manrope(.medium, size: 16))
                    .foregroundColor(value.isEmpty ? .white.opacity(0.6) : .white)
                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(height: 56)
            .background(Color(hex: "#1B1B1B"))
            .cornerRadius(18)
        }
        .buttonStyle(.plain)
    }

    private var photoOptionsPopup: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                .onTapGesture { withAnimation { showPhotoOptions = false } }
            
            VStack(spacing: 14) {
                popupOption(title: "Galeriden Seç", systemImage: "photo.stack") {
                    withAnimation {
                        showPhotoOptions = false
                        showImagePicker = true
                    }
                }
                Text("iOS yalnızca seçtiğiniz görsele erişir; Fotoğraflar için ayrı bir izin gerekmez.")
                    .font(.manrope(.regular, size: 12))
                    .foregroundColor(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                popupOption(title: "Stok Görsel Seç", systemImage: "photo") {
                    showPhotoOptions = false
                    showStockImagePicker = true
                }
                Button {
                    withAnimation { showPhotoOptions = false }
                } label: {
                    Text("Vazgeç")
                        .font(.manrope(.medium, size: 17))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.2), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(Color(hex: "#121212"))
            .cornerRadius(24)
            .padding(.horizontal, 16)
            .offset(y: -120)
        }
        
    }

    private func popupOption(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                Text(title)
                    .font(.manrope(.medium, size: 17))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Color(hex: "#2C2C2C"))
            .cornerRadius(18)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - CategoryPickerPopup
struct CategoryPickerPopup: View {
    let hobbies: [Hobby]
    @Binding var selectedCategory: String
    let onDismiss: () -> Void
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                .onTapGesture(perform: onDismiss)
            
            VStack(spacing: 16) {
                Text("Kategori Seç")
                    .font(.manrope(.bold, size: 18))
                    .foregroundColor(.white)
                    .padding(.top, 20)
                
                if hobbies.isEmpty {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .padding(.bottom, 20)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(hobbies, id: \._id) { hobby in
                                Button {
                                    selectedCategory = hobby.name
                                    onDismiss()
                                } label: {
                                    Text(hobby.name)
                                        .font(.manrope(.medium, size: 16))
                                        .foregroundColor(selectedCategory == hobby.name ? Color(hex: "#FF5C5C") : .white)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 20)
                                        .frame(height: 50)
                                        .background(selectedCategory == hobby.name ? Color(hex: "#FF5C5C").opacity(0.15) : Color(hex: "#2C2C2C"))
                                        .cornerRadius(12)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 20)
                    }
                    .frame(maxHeight: 300)
                }
            }
            .background(Color(hex: "#1B1B1B"))
            .cornerRadius(24)
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - DatePickerPopup
struct DatePickerPopup: View {
    @Binding var selectedDate: Date
    let onContinue: () -> Void
    
    @State private var currentMonth = Date()
    let calendar = Calendar.current
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            
            VStack(spacing: 20) {
                HStack {
                    Text(monthYearString(from: currentMonth))
                        .font(.manrope(.bold, size: 20))
                        .foregroundColor(.white)
                    Spacer()
                    HStack(spacing: 20) {
                        Button(action: { changeMonth(by: -1) }) {
                            Image(systemName: "chevron.left").foregroundColor(.red)
                        }
                        Button(action: { changeMonth(by: 1) }) {
                            Image(systemName: "chevron.right").foregroundColor(.red)
                        }
                    }
                }
                .padding(.horizontal, 10)
                
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 15) {
                    let days = ["Pzt", "Sal", "Çar", "Per", "Cum", "Ct", "Paz"]
                    ForEach(days, id: \.self) { day in
                        Text(day).font(.manrope(.medium, size: 12)).foregroundColor(.gray)
                    }
                    
                    let daysInMonth = calendar.range(of: .day, in: .month, for: currentMonth)!.count
                    let firstWeekday = calendar.component(.weekday, from: startOfMonth(currentMonth)) - 2 // Adjust for Monday start
                    let offset = firstWeekday < 0 ? 6 : firstWeekday
                    
                    ForEach(0..<offset, id: \.self) { _ in
                        Text("").frame(width: 36, height: 36)
                    }
                    
                    ForEach(1...daysInMonth, id: \.self) { day in
                        let isSelected = isSameDay(day: day)
                        Text("\(day)")
                            .font(.manrope(.medium, size: 16))
                            .foregroundColor(isSelected ? .white : .white.opacity(0.8))
                            .frame(width: 36, height: 36)
                            .background(isSelected ? Color.red.opacity(0.8) : Color.clear)
                            .clipShape(Circle())
                            .onTapGesture {
                                selectDay(day)
                                onContinue()
                            }
                    }
                }
            }
            .padding(24)
            .background(Color(hex: "#1B1B1B"))
            .cornerRadius(24)
            .padding(.horizontal, 24)
        }
    }
    
    private func monthYearString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        formatter.locale = Locale(identifier: "tr_TR")
        return formatter.string(from: date).capitalized
    }
    
    private func startOfMonth(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date))!
    }
    
    private func changeMonth(by value: Int) {
        if let newMonth = calendar.date(byAdding: .month, value: value, to: currentMonth) {
            currentMonth = newMonth
        }
    }
    
    private func isSameDay(day: Int) -> Bool {
        let components = calendar.dateComponents([.year, .month, .day], from: selectedDate)
        let currentComponents = calendar.dateComponents([.year, .month], from: currentMonth)
        return components.year == currentComponents.year && components.month == currentComponents.month && components.day == day
    }
    
    private func selectDay(_ day: Int) {
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: selectedDate)
        let currentComponents = calendar.dateComponents([.year, .month], from: currentMonth)
        components.year = currentComponents.year
        components.month = currentComponents.month
        components.day = day
        if let newDate = calendar.date(from: components) {
            selectedDate = newDate
        }
    }
}

// MARK: - TimePickerPopup
struct TimePickerPopup: View {
    @Binding var selectedDate: Date
    let onConfirm: () -> Void
    
    @State private var hour: Int
    @State private var minute: Int
    
    init(selectedDate: Binding<Date>, onConfirm: @escaping () -> Void) {
        self._selectedDate = selectedDate
        self.onConfirm = onConfirm
        let components = Calendar.current.dateComponents([.hour, .minute], from: selectedDate.wrappedValue)
        _hour = State(initialValue: components.hour ?? 0)
        _minute = State(initialValue: components.minute ?? 0)
    }
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            
            VStack(spacing: 24) {
                Text(formattedDate)
                    .font(.manrope(.medium, size: 16))
                    .foregroundColor(.white.opacity(0.8))
                
                HStack(spacing: 0) {
                    Picker("Saat", selection: $hour) {
                        ForEach(0..<24) { h in
                            Text(String(format: "%02d", h)).tag(h)
                                .foregroundColor(.white)
                                .font(.manrope(.bold, size: 24))
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 100)
                    .clipped()
                    
                    Text(":")
                        .font(.manrope(.bold, size: 24))
                        .foregroundColor(.white)
                    
                    Picker("Dakika", selection: $minute) {
                        ForEach(0..<60) { m in
                            Text(String(format: "%02d", m)).tag(m)
                                .foregroundColor(.white)
                                .font(.manrope(.bold, size: 24))
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 100)
                    .clipped()
                }
                .frame(height: 150)
                .background(Color(hex: "#2C2C2C"))
                .cornerRadius(18)
                
                Button(action: confirmTime) {
                    Text("Saati Onayla")
                        .font(.manrope(.bold, size: 18))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color(hex: "#FF5C5C"))
                        .cornerRadius(18)
                }
            }
            .padding(24)
            .background(Color(hex: "#1B1B1B"))
            .cornerRadius(24)
            .padding(.horizontal, 24)
        }
    }
    
    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMMM yyyy"
        formatter.locale = Locale(identifier: "tr_TR")
        return formatter.string(from: selectedDate)
    }
    
    private func confirmTime() {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: selectedDate)
        components.hour = hour
        components.minute = minute
        if let newDate = Calendar.current.date(from: components) {
            selectedDate = newDate
        }
        onConfirm()
    }
}

// MARK: - Helper Extensions
extension View {
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content) -> some View {

        ZStack(alignment: alignment) {
            placeholder().opacity(shouldShow ? 1 : 0)
            self
        }
    }
}

// MARK: - ImagePicker
import PhotosUI

struct ImagePicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: ImagePicker

        init(_ parent: ImagePicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)

            guard let provider = results.first?.itemProvider else { return }

            if provider.canLoadObject(ofClass: UIImage.self) {
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    let uiImage = object as? UIImage
                    DispatchQueue.main.async {
                        self.parent.image = uiImage
                    }
                }
            }
        }
    }
}

#Preview {
    CreateRoomView(onBack: {})
}
