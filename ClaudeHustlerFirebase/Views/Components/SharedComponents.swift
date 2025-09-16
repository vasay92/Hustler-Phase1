


// SharedComponents.swift
// Consolidated shared components to avoid duplicate declarations
// Path: ClaudeHustlerFirebase/Views/Components/SharedComponents.swift

import SwiftUI
import PhotosUI
import FirebaseStorage

// MARK: - Unified Image Picker
struct UnifiedImagePicker: UIViewControllerRepresentable {
    @Binding var images: [UIImage]
    @Binding var singleImage: UIImage?
    let selectionLimit: Int
    @Environment(\.dismiss) var dismiss
    
    init(images: Binding<[UIImage]> = .constant([]),
         singleImage: Binding<UIImage?> = .constant(nil),
         selectionLimit: Int = 10) {
        self._images = images
        self._singleImage = singleImage
        self.selectionLimit = selectionLimit
    }
    
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = singleImage != nil ? 1 : selectionLimit
        
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: UnifiedImagePicker
        
        init(_ parent: UnifiedImagePicker) {
            self.parent = parent
        }
        
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            
            for result in results {
                if result.itemProvider.canLoadObject(ofClass: UIImage.self) {
                    result.itemProvider.loadObject(ofClass: UIImage.self) { [weak self] image, error in
                        if let image = image as? UIImage {
                            DispatchQueue.main.async {
                                if self?.parent.singleImage != nil {
                                    self?.parent.singleImage = image
                                } else {
                                    self?.parent.images.append(image)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Unified Share Sheet
struct UnifiedShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Unified Star Rating View
struct UnifiedStarRatingView: View {
    let rating: Double
    let maxRating: Int
    let starSize: CGFloat
    let starColor: Color
    
    init(rating: Double,
         maxRating: Int = 5,
         starSize: CGFloat = 16,
         starColor: Color = .orange) {
        self.rating = rating
        self.maxRating = maxRating
        self.starSize = starSize
        self.starColor = starColor
    }
    
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...maxRating, id: \.self) { index in
                Image(systemName: starImage(for: index))
                    .font(.system(size: starSize))
                    .foregroundColor(starColor)
            }
        }
    }
    
    private func starImage(for index: Int) -> String {
        let filled = Double(index) <= rating
        let halfFilled = Double(index) - 0.5 <= rating && Double(index) > rating
        
        if filled {
            return "star.fill"
        } else if halfFilled {
            return "star.leadinghalf.filled"
        } else {
            return "star"
        }
    }
}

// MARK: - Interactive Star Rating (for input)
struct InteractiveStarRating: View {
    @Binding var rating: Int
    let maxRating: Int
    let starSize: CGFloat
    
    init(rating: Binding<Int>, maxRating: Int = 5, starSize: CGFloat = 30) {
        self._rating = rating
        self.maxRating = maxRating
        self.starSize = starSize
    }
    
    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...maxRating, id: \.self) { star in
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        rating = star
                    }
                }) {
                    Image(systemName: star <= rating ? "star.fill" : "star")
                        .font(.system(size: starSize))
                        .foregroundColor(star <= rating ? .orange : .gray)
                        .scaleEffect(star == rating ? 1.2 : 1.0)
                }
            }
        }
    }
}

// MARK: - Safe Array Extension
extension Array {
    subscript(safe index: Int) -> Element? {
        return index >= 0 && index < count ? self[index] : nil
    }
}

// MARK: - Identifiable String Wrapper
struct IdentifiableString: Identifiable {
    let id = UUID()
    let value: String
}

// MARK: - Empty State View Component
struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    let actionTitle: String?
    let action: (() -> Void)?
    
    init(icon: String,
         title: String,
         subtitle: String,
         actionTitle: String? = nil,
         action: (() -> Void)? = nil) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = actionTitle
        self.action = action
    }
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 60))
                .foregroundColor(.gray)
            
            Text(title)
                .font(.title2)
                .fontWeight(.semibold)
            
            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            if let actionTitle = actionTitle, let action = action {
                Button(action: action) {
                    Text(actionTitle)
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.blue)
                        .cornerRadius(20)
                }
            }
        }
        .padding()
    }
}

// MARK: - Loading Overlay Component
struct LoadingOverlay: View {
    let message: String
    let progress: Double?
    
    init(message: String = "Loading...", progress: Double? = nil) {
        self.message = message
        self.progress = progress
    }
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
            
            VStack(spacing: 20) {
                if let progress = progress {
                    ProgressView(value: progress)
                        .progressViewStyle(CircularProgressViewStyle())
                        .scaleEffect(1.5)
                } else {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.5)
                }
                
                Text(message)
                    .font(.headline)
                    .foregroundColor(.white)
            }
            .padding(30)
            .background(Color.black.opacity(0.8))
            .cornerRadius(20)
        }
    }
}
