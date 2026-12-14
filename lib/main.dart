import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(BusinessLocatorApp());
}

class BusinessLocatorApp extends StatelessWidget {
  const BusinessLocatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ri-ReShopEx (Business Locator)',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        fontFamily: 'Inter',
      ),
      home: MapScreen(),
    );
  }
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  _MapScreenState createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late GoogleMapController mapController;
  Set<Marker> markers = {};
  LatLng? selectedLocation;
  String? businessName;
  String? businessType;
  bool isAddingBusiness = false;
  List<Map<String, dynamic>> _businesses = [];
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final LatLng _urdanetaLocation =
      const LatLng(15.98776584206113, 120.57316910317932);
  final double _defaultZoom = 12;
  FirebaseFirestore _firestore =
      FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    _loadBusinesses(); // Load businesses from Firestore when the screen initializes
    // Listen for changes in the search bar
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
        _updateMarkers(); // Update markers whenever search query changes
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Called when the map is created
  void _onMapCreated(GoogleMapController controller) {
    mapController = controller;
  }

  // Load businesses from Firestore
  Future<void> _loadBusinesses() async {
    try {
      // Get all documents from the 'businesses' collection
      QuerySnapshot<Map<String, dynamic>> snapshot =
          await _firestore.collection('businesses').get();

      // Convert documents to a list of maps, including the document ID
      List<Map<String, dynamic>> businesses = snapshot.docs.map((doc) {
        Map<String, dynamic> data = doc.data();
        data['id'] = doc.id; // Store the document ID for later use (e.g., getting items)
        return data;
      }).toList();

      setState(() {
        _businesses = businesses;
        _updateMarkers(); // Update map markers after loading businesses
      });
    } catch (e) {
      print("Error loading businesses: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Failed to load businesses. Check your connection.')),
        );
      }
    }
  }

  // Add a business to Firestore
  Future<void> _addBusinessToFirestore(
      String name, String type, LatLng location) async {
    try {
      await _firestore.collection('businesses').add({
        'name': name,
        'type': type,
        'latitude': location.latitude,
        'longitude': location.longitude,
      });
      await _loadBusinesses();
    } catch (e) {
      print("Error adding business: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to add business.')),
        );
      }
    }
  }

  // Get items for a specific business from its subcollection
  Future<List<Map<String, dynamic>>> _getItemsForBusiness(String businessId) async {
    try {
      QuerySnapshot<Map<String, dynamic>> snapshot = await _firestore
          .collection('businesses')
          .doc(businessId)
          .collection('items')
          .get();
      return snapshot.docs.map((doc) {
        Map<String, dynamic> data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      print("Error getting items: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to load items.')),
        );
      }
      return [];
    }
  }

  // Show dialog to display items for a business
  Future<void> _showItemsForBusiness(
      String businessId, String businessName) async {
    List<Map<String, dynamic>> items = await _getItemsForBusiness(businessId);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Items for $businessName'),
          content: SingleChildScrollView(
            child: items.isEmpty
                ? const Text('No items added yet.')
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: items.map((item) {
                      return ListTile(
                        title: Text(item['name']),
                        subtitle:
                            Text('Price: \$${item['price'].toStringAsFixed(2)}'),
                      );
                    }).toList(),
                  ),
          ),
          actions: [
            TextButton(
              child: const Text('Close'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            ElevatedButton(
              child: const Text('Add Item'),
              onPressed: () {
                Navigator.of(context).pop();
                _showAddItemDialog(businessId, businessName);
              },
            ),
          ],
        );
      },
    );
  }

  // Function to show the Add Item Dialog
  Future<void> _showAddItemDialog(String businessId, String businessName) async {
    String? itemName;
    double? itemPrice;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('Add Item to $businessName'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextField(
                      decoration: const InputDecoration(labelText: 'Item Name'),
                      onChanged: (value) {
                        itemName = value;
                      },
                    ),
                    TextField(
                      decoration: const InputDecoration(labelText: 'Item Price'),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (value) {
                        try {
                          itemPrice = double.tryParse(value); 
                        } catch (e) {
                          itemPrice = null;
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  child: const Text('Cancel'),
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                ),
                ElevatedButton(
                  child: const Text('Add'),
                  onPressed: () async {
                    if (itemName != null &&
                        itemName!.isNotEmpty &&
                        itemPrice != null) {
                      await _addItemToBusiness(businessId, itemName!, itemPrice!);
                      Navigator.of(context).pop(); // Close add item dialog
                      // Optionally, re-open the items list dialog to show new item
                      _showItemsForBusiness(businessId, businessName);
                    } else {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content:
                                  Text('Please enter both item name and a valid price.')),
                        );
                      }
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Function to Add Item to Firestore subcollection
  Future<void> _addItemToBusiness(
      String businessId, String itemName, double itemPrice) async {
    try {
      await _firestore
          .collection('businesses') //cpllection for businesses
          .doc(businessId)
          .collection('items') //sub collection for items
          .add({
        'name': itemName,
        'price': itemPrice,
      });
    } catch (e) {
      print("Error adding item: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to add item.')),
        );
      }
    }
  }

  // Handles tapping on the map to select a location
  void _handleTap(LatLng tappedPoint) {
    setState(() {
      selectedLocation = tappedPoint;
      markers.clear(); // Clear existing markers
      // Add a temporary marker for the selected location
      markers.add(
        Marker(
          markerId: const MarkerId('selectedLocation'),
          position: selectedLocation!,
          infoWindow: const InfoWindow(
            title: 'Selected Location',
            snippet: 'Tap here to add a business',
          ),
          onTap: () {
            // Show the add business dialog when the selection marker is tapped
            _showAddBusinessDialog();
          },
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange), // Distinct color
        ),
      );
      // Re-add all existing business markers after showing the selection marker
      _updateMarkers();
    });
  }

  // Show dialog to input business details
  void _showAddBusinessDialog() {
    businessName = null; // Reset
    businessType = null; // Reset
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Add New Business'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextField(
                      decoration:
                          const InputDecoration(labelText: 'Business Name'),
                      onChanged: (value) {
                        setState(() {
                          businessName = value;
                        });
                      },
                    ),
                    TextField(
                      decoration:
                          const InputDecoration(labelText: 'Business Type'),
                      onChanged: (value) {
                        setState(() {
                          businessType = value;
                        });
                      },
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  child: const Text('Cancel'),
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                ),
                ElevatedButton(
                  child: const Text('Add Business'),
                  onPressed: () async {
                    if (businessName != null &&
                        businessName!.isNotEmpty &&
                        businessType != null &&
                        businessType!.isNotEmpty &&
                        selectedLocation != null) {
                      await _addBusinessToFirestore(
                          businessName!, businessType!, selectedLocation!);
                      if (mounted) Navigator.of(context).pop(); // Close the dialog
                    } else {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text(
                                  'Please enter both business name and type.')),
                        );
                      }
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Get the user's current location and move map camera
  Future<void> _goToCurrentLocation() async {
    if (!await _checkLocationServicePermission()) {
      return;
    }
    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      mapController.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: LatLng(position.latitude, position.longitude),
            zoom: 15,
          ),
        ),
      );
    } catch (e) {
      print("Error getting current location: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not get current location.')),
        );
      }
    }
  }

  // Check if location services are enabled and request permissions if needed
  Future<bool> _checkLocationServicePermission() async {
    bool isEnabled = await Geolocator.isLocationServiceEnabled();
    if (!isEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location services are disabled. Please enable them in the settings.',
            ),
          ),
        );
      }
      return false;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Location permission denied. Please allow location access for the app.',
              ),
            ),
          );
        }
        return false;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location permission permanently denied. Please enable it in app settings.',
            ),
          ),
        );
      }
      return false;
    }
    return true;
  }

  // Updates the map markers based on the currently filtered businesses
  void _updateMarkers() {
    setState(() {
      markers.clear(); // Clear existing markers

      // Add a marker for the currently selected location
      if (selectedLocation != null) {
        markers.add(
          Marker(
            markerId: const MarkerId('selectedLocation'),
            position: selectedLocation!,
            infoWindow: const InfoWindow(
              title: 'Selected Location',
              snippet: 'Tap here to add a business',
            ),
            onTap: () {
              _showAddBusinessDialog();
            },
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
          ),
        );
      }

      // Add markers for all filtered businesses
      for (var business in _filteredBusinesses) {
        final LatLng businessLocation =
            LatLng(business['latitude'], business['longitude']);
        markers.add(
          Marker(
            markerId: MarkerId(business['id']),
            position: businessLocation,
            infoWindow: InfoWindow(
              title: business['name'],
              snippet: business['type'],
              onTap: () {
                _showItemsForBusiness(business['id'], business['name']);
              },
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen), // Green for businesses
          ),
        );
      }
    });
  }

  // Getter to provide the list of businesses filtered by the search query
  List<Map<String, dynamic>> get _filteredBusinesses {
    if (_searchQuery.isEmpty) {
      return _businesses;
    } else {
      return _businesses.where((business) {
        
        return business['name']
            .toLowerCase()
            .contains(_searchQuery.toLowerCase());
      }).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Business Locator'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            onPressed: _goToCurrentLocation,
            tooltip: 'Go to my current location',
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60.0), 
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8.0, 0.0, 8.0, 8.0), 
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search businesses...',
                prefixIcon: Icon(Icons.search, color: Colors.grey),
                filled: true,
                fillColor: Colors.white,
                contentPadding: EdgeInsets.symmetric(vertical: 10.0, horizontal: 15.0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8.0)),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8.0)),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8.0)),
                  borderSide: BorderSide(color: Colors.blue, width: 2.0),
                ),
              ),
              style: const TextStyle(color: Colors.black),
            ),
          ),
        ),
      ),
      body: GoogleMap(
        onMapCreated: _onMapCreated,
        initialCameraPosition: CameraPosition(
          target: _urdanetaLocation,
          zoom: _defaultZoom,
        ),
        markers: markers, 
        onTap: _handleTap, 
        myLocationButtonEnabled: false, 
        myLocationEnabled: true, 
        zoomControlsEnabled: true, 
      ),
    );
  }
}

