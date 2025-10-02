// Simple script to create owner account in Firebase
// Run this in Firebase Console -> Functions -> Run in browser console

const admin = require('firebase-admin');

// Initialize Firebase Admin (this will be available in Firebase Console)
const db = admin.database();

// Create owner account data
const ownerData = {
  email: 'owner@biotechlabs.com',
  displayName: 'Owner',
  role: 'owner',
  createdAt: Date.now(),
  lastLogin: Date.now(),
  updatedAt: Date.now()
};

// Set the owner account in database
db.ref('users/MI9BTPUws8W6opDLnbo2SA0PcO73').set(ownerData)
  .then(() => {
    console.log('✅ Owner account created successfully!');
    console.log('📧 Email: owner@biotechlabs.com');
    console.log('🔑 Password: owner123');
    console.log('👑 Role: owner');
  })
  .catch((error) => {
    console.error('❌ Error creating owner account:', error);
  });
