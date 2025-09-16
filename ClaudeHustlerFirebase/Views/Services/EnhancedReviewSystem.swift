


// EnhancedReviewSystem.swift
// Complete review system with validation, editing, and notifications
// Path: ClaudeHustlerFirebase/Services/EnhancedReviewSystem.swift

import SwiftUI
import FirebaseFirestore
import FirebaseAuth

// MARK: - Enhanced Firebase Service Extension for Reviews
extension FirebaseService {
    
    // MARK: - Review Validation
    
    func canUserReview(userId: String) async -> (canReview: Bool, reason: String?) {
        guard let reviewerId = currentUser?.id else {
            return (false, "You must be logged in to write a review")
        }
        
        // Check if reviewing self
        if reviewerId == userId {
            return (false, "You cannot review your own profile")
        }
        
        // Check for existing review
        do {
            let existingReviews = try await db.collection("reviews")
                .whereField("reviewerId", isEqualTo: reviewerId)
                .whereField("reviewedUserId", isEqualTo: userId)
                .getDocuments()
            
            if !existingReviews.documents.isEmpty {
                return (false, "You have already reviewed this user")
            }
            
            // Check if user has had a transaction with this person (optional)
            // This could be implemented based on your business logic
            
            return (true, nil)
        } catch {
            return (false, "Error checking review eligibility")
        }
    }
    
    // MARK: - Enhanced Review Creation with Validation
    
    func createValidatedReview(
        for userId: String,
        rating: Int,
        text: String,
        images: [UIImage] = [],
        servicePostId: String? = nil
    ) async throws -> Review {
        
        // Validate ability to review
        let validation = await canUserReview(userId: userId)
        guard validation.canReview else {
            throw NSError(
                domain: "ReviewService",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: validation.reason ?? "Cannot create review"]
            )
        }
        
        // Validate input
        guard rating >= 1 && rating <= 5 else {
            throw NSError(
                domain: "ReviewService",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "Rating must be between 1 and 5"]
            )
        }
        
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NSError(
                domain: "ReviewService",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "Review text cannot be empty"]
            )
        }
        
        guard text.count >= 10 else {
            throw NSError(
                domain: "ReviewService",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "Review must be at least 10 characters"]
            )
        }
        
        guard text.count <= 1000 else {
            throw NSError(
                domain: "ReviewService",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "Review cannot exceed 1000 characters"]
            )
        }
        
        // Create the review
        return try await createReview(
            for: userId,
            rating: rating,
            text: text,
            images: images
        )
    }
    
    // MARK: - Edit Review with Version History
    
    func editReview(
            reviewId: String,
            newRating: Int,
            newText: String,
            addImages: [UIImage] = [],
            removeImageURLs: [String] = []
        ) async throws {
            guard let currentUserId = currentUser?.id else {
                throw NSError(
                    domain: "ReviewService",
                    code: 401,
                    userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]
                )
            }
            
            // Fetch existing review
            let reviewDoc = try await db.collection("reviews").document(reviewId).getDocument()
            guard let review = try? reviewDoc.data(as: Review.self) else {
                throw NSError(
                    domain: "ReviewService",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "Review not found"]
                )
            }
            
            // Verify ownership
            guard review.reviewerId == currentUserId else {
                throw NSError(
                    domain: "ReviewService",
                    code: 403,
                    userInfo: [NSLocalizedDescriptionKey: "You can only edit your own reviews"]
                )
            }
            
            // Save to history before editing
            try await saveReviewHistory(review: review)
            
            // Upload new images
            var updatedMediaURLs = review.mediaURLs
            for imageURL in removeImageURLs {
                updatedMediaURLs.removeAll { $0 == imageURL }
            }
            
            for (index, image) in addImages.enumerated() {
                let path = "reviews/\(currentUserId)/\(UUID().uuidString)_\(index).jpg"
                let url = try await uploadImage(image, path: path)
                updatedMediaURLs.append(url)
            }
            
            // Update review
            let updateData: [String: Any] = [
                "rating": newRating,
                "text": newText,
                "mediaURLs": updatedMediaURLs,
                "updatedAt": Date(),
                "isEdited": true
            ]
            
            try await db.collection("reviews").document(reviewId).updateData(updateData)
            
            // Update user rating (now public method)
            await updateUserRating(userId: review.reviewedUserId)
            
            // Send notification (now public method, fixed type)
            await createReviewNotification(
                for: review.reviewedUserId,
                reviewId: reviewId,
                type: ReviewNotification.ReviewNotificationType.reviewEdit,
                fromUserId: currentUserId,
                fromUserName: currentUser?.name ?? "User"
            )
        }
        
        // MARK: - Fixed Helpful Vote Toggle
        
        func toggleHelpfulVote(reviewId: String) async throws -> (isHelpful: Bool, count: Int) {
            guard let userId = currentUser?.id else {
                throw NSError(
                    domain: "ReviewService",
                    code: 401,
                    userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]
                )
            }
            
            let reviewRef = db.collection("reviews").document(reviewId)
            
            // Fixed: Properly type the return value
            let result = try await db.runTransaction { (transaction, errorPointer) -> (Bool, Int)? in
                let reviewDoc: DocumentSnapshot
                do {
                    reviewDoc = try transaction.getDocument(reviewRef)
                } catch let fetchError as NSError {
                    errorPointer?.pointee = fetchError
                    return nil
                }
                
                guard let review = try? reviewDoc.data(as: Review.self) else {
                    errorPointer?.pointee = NSError(
                        domain: "ReviewService",
                        code: 404,
                        userInfo: [NSLocalizedDescriptionKey: "Review not found"]
                    )
                    return nil
                }
                
                var helpfulVotes = review.helpfulVotes
                let isCurrentlyHelpful = helpfulVotes.contains(userId)
                
                if isCurrentlyHelpful {
                    helpfulVotes.removeAll { $0 == userId }
                } else {
                    helpfulVotes.append(userId)
                    
                    // Send notification for helpful vote (async in separate task)
                    Task {
                        await self.createReviewNotification(
                            for: review.reviewerId,
                            reviewId: reviewId,
                            type: ReviewNotification.ReviewNotificationType.helpfulVote,
                            fromUserId: userId,
                            fromUserName: self.currentUser?.name ?? "User"
                        )
                    }
                }
                
                transaction.updateData(["helpfulVotes": helpfulVotes], forDocument: reviewRef)
                
                return (!isCurrentlyHelpful, helpfulVotes.count)
            }
            
            // Handle the optional result
            guard let finalResult = result else {
                throw NSError(
                    domain: "ReviewService",
                    code: 500,
                    userInfo: [NSLocalizedDescriptionKey: "Transaction failed"]
                )
            }
            
            return finalResult
        }
        
        // MARK: - Private Helper Method (keep this private)
        
        private func saveReviewHistory(review: Review) async throws {
            let historyData: [String: Any] = [
                "reviewId": review.id ?? "",
                "rating": review.rating,
                "text": review.text,
                "mediaURLs": review.mediaURLs,
                "savedAt": Date()
            ]
            
            try await db.collection("reviewHistory").addDocument(data: historyData)
        }
    }
    
    // MARK: - Helpful Votes with Persistence
    
    func toggleHelpfulVote(reviewId: String) async throws -> (isHelpful: Bool, count: Int) {
        guard let userId = currentUser?.id else {
            throw NSError(
                domain: "ReviewService",
                code: 401,
                userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]
            )
        }
        
        let reviewRef = db.collection("reviews").document(reviewId)
        
        return try await db.runTransaction { transaction, errorPointer in
            let reviewDoc: DocumentSnapshot
            do {
                reviewDoc = try transaction.getDocument(reviewRef)
            } catch let fetchError as NSError {
                errorPointer?.pointee = fetchError
                return (false, 0)
            }
            
            guard var review = try? reviewDoc.data(as: Review.self) else {
                errorPointer?.pointee = NSError(
                    domain: "ReviewService",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "Review not found"]
                )
                return (false, 0)
            }
            
            var helpfulVotes = review.helpfulVotes
            let isCurrentlyHelpful = helpfulVotes.contains(userId)
            
            if isCurrentlyHelpful {
                helpfulVotes.removeAll { $0 == userId }
            } else {
                helpfulVotes.append(userId)
                
                // Send notification for helpful vote
                Task {
                    await self.createReviewNotification(
                        for: review.reviewerId,
                        reviewId: reviewId,
                        type: .helpfulVote,
                        fromUserId: userId,
                        fromUserName: self.currentUser?.name ?? "User"
                    )
                }
            }
            
            transaction.updateData(["helpfulVotes": helpfulVotes], forDocument: reviewRef)
            
            return (!isCurrentlyHelpful, helpfulVotes.count)
        }
    }
    
    // MARK: - Review Statistics
    
    func getDetailedReviewStats(for userId: String) async -> ReviewStatistics {
        let reviews = await loadReviews(for: userId)
        
        guard !reviews.isEmpty else {
            return ReviewStatistics()
        }
        
        var stats = ReviewStatistics()
        stats.totalReviews = reviews.count
        
        // Calculate breakdown
        for rating in 1...5 {
            let count = reviews.filter { $0.rating == rating }.count
            stats.ratingBreakdown[rating] = count
        }
        
        // Calculate average
        let totalRating = reviews.reduce(0) { $0 + $1.rating }
        stats.averageRating = Double(totalRating) / Double(reviews.count)
        
        // Calculate percentages
        for (rating, count) in stats.ratingBreakdown {
            stats.ratingPercentages[rating] = Double(count) / Double(reviews.count) * 100
        }
        
        // Recent reviews (last 30 days)
        let thirtyDaysAgo = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        stats.recentReviews = reviews.filter { $0.createdAt > thirtyDaysAgo }.count
        
        // Reviews with photos
        stats.reviewsWithPhotos = reviews.filter { !$0.mediaURLs.isEmpty }.count
        
        // Reviews with replies
        stats.reviewsWithReplies = reviews.filter { $0.reply != nil }.count
        
        // Most helpful review
        if let mostHelpful = reviews.max(by: { $0.helpfulVotes.count < $1.helpfulVotes.count }),
           mostHelpful.helpfulVotes.count > 0 {
            stats.mostHelpfulReviewId = mostHelpful.id
        }
        
        return stats
    }


// MARK: - Review Statistics Model
struct ReviewStatistics {
    var totalReviews: Int = 0
    var averageRating: Double = 0.0
    var ratingBreakdown: [Int: Int] = [:]
    var ratingPercentages: [Int: Double] = [:]
    var recentReviews: Int = 0
    var reviewsWithPhotos: Int = 0
    var reviewsWithReplies: Int = 0
    var mostHelpfulReviewId: String?
}

// MARK: - Enhanced Review View Components

struct EnhancedReviewCard: View {
    let review: Review
    let isProfileOwner: Bool
    let onReply: () -> Void
    let onEdit: () -> Void
    
    @State private var isHelpful: Bool
    @State private var helpfulCount: Int
    @State private var isUpdating = false
    @State private var showFullText = false
    @StateObject private var firebase = FirebaseService.shared
    
    init(review: Review, isProfileOwner: Bool, onReply: @escaping () -> Void, onEdit: @escaping () -> Void) {
        self.review = review
        self.isProfileOwner = isProfileOwner
        self.onReply = onReply
        self.onEdit = onEdit
        
        let currentUserId = FirebaseService.shared.currentUser?.id ?? ""
        _isHelpful = State(initialValue: review.helpfulVotes.contains(currentUserId))
        _helpfulCount = State(initialValue: review.helpfulVotes.count)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            reviewHeader
            
            // Rating
            HStack {
                UnifiedStarRatingView(rating: Double(review.rating))
                if review.isEdited {
                    Text("(edited)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text(review.createdAt, style: .relative)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Review Text
            reviewTextSection
            
            // Images
            if !review.mediaURLs.isEmpty {
                reviewImagesSection
            }
            
            // Reply
            if let reply = review.reply {
                replySection(reply)
            }
            
            // Actions
            actionButtons
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
    
    @ViewBuilder
    private var reviewHeader: some View {
        HStack {
            // Profile Image
            AsyncImage(url: URL(string: review.reviewerProfileImage ?? "")) { image in
                image
                    .resizable()
                    .scaledToFill()
            } placeholder: {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .overlay(
                        Text(String(review.reviewerName?.first ?? "?"))
                            .foregroundColor(.white)
                    )
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 2) {
                Text(review.reviewerName ?? "Anonymous")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                
                if let reviewNumber = review.reviewNumber, reviewNumber > 1 {
                    Text("Review #\(reviewNumber)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            if review.reviewerId == firebase.currentUser?.id {
                Menu {
                    Button(action: onEdit) {
                        Label("Edit", systemImage: "pencil")
                    }
                    
                    Button(role: .destructive) {
                        Task {
                            try await firebase.deleteReview(review.id ?? "")
                        }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.secondary)
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .clipShape(Circle())
                }
            }
        }
    }
    
    @ViewBuilder
    private var reviewTextSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            if review.text.count > 150 && !showFullText {
                Text(String(review.text.prefix(150)) + "...")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                
                Button(action: { showFullText = true }) {
                    Text("Read more")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
            } else {
                Text(review.text)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                
                if review.text.count > 150 && showFullText {
                    Button(action: { showFullText = false }) {
                        Text("Show less")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var reviewImagesSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(review.mediaURLs, id: \.self) { imageURL in
                    AsyncImage(url: URL(string: imageURL)) { image in
                        image
                            .resizable()
                            .scaledToFill()
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.gray.opacity(0.2))
                            .overlay(ProgressView())
                    }
                    .frame(width: 100, height: 100)
                    .clipped()
                    .cornerRadius(8)
                }
            }
        }
    }
    
    private func replySection(_ reply: ReviewReply) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "arrow.turn.down.right")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("Owner's Reply")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.secondary)
            }
            
            Text(reply.text)
                .font(.subheadline)
                .padding(10)
                .background(Color.blue.opacity(0.1))
                .cornerRadius(8)
        }
        .padding(.leading, 20)
    }
    
    @ViewBuilder
    private var actionButtons: some View {
        HStack(spacing: 16) {
            // Helpful button
            Button(action: {
                Task {
                    await toggleHelpful()
                }
            }) {
                HStack(spacing: 4) {
                    Image(systemName: isHelpful ? "hand.thumbsup.fill" : "hand.thumbsup")
                        .font(.caption)
                    Text(helpfulCount > 0 ? "Helpful (\(helpfulCount))" : "Helpful")
                        .font(.caption)
                }
                .foregroundColor(isHelpful ? .blue : .secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isHelpful ? Color.blue.opacity(0.1) : Color.gray.opacity(0.1))
                .cornerRadius(15)
            }
            .disabled(isUpdating)
            
            // Reply button (for profile owner)
            if isProfileOwner && review.reply == nil {
                Button(action: onReply) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.caption)
                        Text("Reply")
                            .font(.caption)
                    }
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(15)
                }
            }
            
            Spacer()
        }
    }
    
    private func toggleHelpful() async {
        isUpdating = true
        
        do {
            let result = try await firebase.toggleHelpfulVote(reviewId: review.id ?? "")
            await MainActor.run {
                isHelpful = result.isHelpful
                helpfulCount = result.count
                isUpdating = false
            }
        } catch {
            print("Error toggling helpful: \(error)")
            await MainActor.run {
                isUpdating = false
            }
        }
    }
}

// Note: StarRatingView moved to SharedComponents.swift as UnifiedStarRatingView
