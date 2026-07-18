# 🇧🇩 Quiz App BD

**Quiz App BD** is a modern, premium MCQ quiz platform built for Bangladesh. It allows users to practice quizzes, improve their knowledge, compete on the leaderboard, and track their progress through a clean and simple mobile experience.

The app uses **BDApps Subscription API** for secure mobile number verification and subscription management.

---

# ✨ Features

- 🎯 General Knowledge MCQ Quiz
- 📚 Multiple Quiz Categories
- 🏆 Global Leaderboard
- ⭐ XP & Level System
- 🔥 Daily Streak
- 📊 Quiz Statistics
- 👤 Personal Profile
- 📈 Category Progress
- 🏅 Achievements
- 🎨 Premium Material 3 UI
- ⚡ Fast & Responsive Experience
- 🔒 Secure BDApps Subscription

---

# 🌐 Official Website

https://quiz.skillproof.top/

---

# 📱 Supported Mobile Operators

Currently supported:

- ✅ Robi (018)
- ✅ Airtel (016)

> **Subscription Charge:** **2 BDT/day + VAT**

Other operators are currently not supported.

---

# 🚀 How It Works

The subscription process is designed to be as simple as possible.

## Step 1

Visit

https://quiz.skillproof.top/

or open the mobile application.

---

## Step 2

Enter your Robi (018) or Airtel (016) mobile number.

---

## Step 3

The app checks your subscription status automatically.

### If already subscribed

✅ You are taken directly to the Dashboard.

No OTP is required.

---

### If not subscribed

An OTP is automatically sent to your mobile number.

---

## Step 4

Enter the OTP.

After successful verification your subscription becomes active.

---

## Step 5

You are redirected directly to your Dashboard.

---

# 🏠 Dashboard

After logging in you can access:

- Quiz Categories
- Daily Quiz
- XP
- Levels
- Leaderboard
- Quiz Results
- Category Progress
- Personal Profile
- Statistics
- Premium Features

---

# 📊 Quiz Features

- Multiple Choice Questions
- Instant Result
- Score Tracking
- XP Rewards
- Performance Analysis
- Progress Saving
- Category Completion
- History Tracking

---

# 👤 Profile

The profile page includes:

- Display Name
- Mobile Number
- Subscription Status
- Total XP
- Current Level
- Total Coins
- Quiz Statistics
- Category Progress
- Leaderboard Rank

All profile data is stored securely in **Firebase Firestore**.

---

# 🔥 Leaderboard

Compete with other players.

Leaderboard ranks users based on:

- XP
- Quiz Performance
- Correct Answers
- Activity

---

# 💾 Cloud Storage

The application stores user progress in **Firebase Firestore**.

Saved information includes:

- Quiz Results
- XP
- Leaderboard Data
- Category Progress
- User Profile
- Statistics
- Subscription-related User Data

---

# 🔐 Authentication

The application does **not** use Firebase Authentication.

Authentication is handled through:

- BDApps Mobile Number Verification
- OTP Verification
- Secure PHP Backend APIs

---

# 📡 Backend

The mobile app communicates with the production backend.

Main APIs include:

- check_subscription.php
- send_otp.php
- verify_otp.php
- unsubscribe.php

Business logic remains on the server.

---

# 🎨 UI

The application follows Google's Material 3 Design.

Theme:

- White
- Emerald
- Blue

Features:

- Responsive Layout
- Smooth Animations
- Modern Cards
- Premium Buttons
- Better Typography
- Better Icons

---

# 🛠 Technology Stack

### Mobile

- Flutter
- Dart

### Backend

- PHP
- BDApps API

### Database

- Firebase Firestore

### Hosting

- Production PHP Server

---

# 📂 Project Structure

```
client_app/
landing_website/
backend/
firebase/
```

---

# 📥 Installation

Clone the repository.

```bash
git clone <repository-url>
```

Install dependencies.

```bash
flutter pub get
```

Run the application.

```bash
flutter run
```

Build Release APK.

```bash
flutter build apk --release
```

Build Release AAB.

```bash
flutter build appbundle --release
```

---

# 📱 APK

The latest APK is available from the official website after successful subscription.

---

# 🔄 Subscription Flow

```
Open App
      │
      ▼
Enter Mobile Number
      │
      ▼
Check Subscription
      │
 ┌────┴─────┐
 │          │
 ▼          ▼
Registered  Not Registered
 │              │
 ▼              ▼
Dashboard     Send OTP
                  │
                  ▼
             Verify OTP
                  │
                  ▼
             Dashboard
```

---

# 🔒 Security

- Secure OTP Verification
- Server-side Subscription Validation
- Firestore Cloud Storage
- Protected Backend APIs
- No Client-side Subscription Bypass

---

# ❤️ About

Quiz App BD is built to make learning enjoyable for Bangladeshi users through interactive quizzes and a clean, modern experience.

Whether you're preparing for exams, improving your general knowledge, or simply having fun, Quiz App BD provides a fast and engaging platform to learn every day.

---

# 📞 Support

Website:

https://quiz.skillproof.top/

---

# 🇧🇩 Made with ❤️ in Bangladesh