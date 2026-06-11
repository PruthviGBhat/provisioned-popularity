import React, { useState, useEffect } from 'react';
import './TrendCard.css';
import { getTrendingPosts } from '../../api/PostRequest';

const TrendCard = () => {
  const [trendingData, setTrendingData] = useState([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const fetchTrendingPosts = async () => {
      try {
        const response = await getTrendingPosts();
        if (response.data && response.data.trending) {
          setTrendingData(response.data.trending);
        }
      } catch (error) {
        console.error('Error fetching trending posts:', error);
      } finally {
        setLoading(false);
      }
    };
    fetchTrendingPosts();
  }, []);

  if (loading) {
    return <div className='TrendCard'><h3>Trending for you</h3><div>Loading...</div></div>;
  }

  return (
    <div className='TrendCard'>
      <h3>Trending for you</h3>

      {trendingData.map((trend, index) => {
        return (
          <div className="trend" key={trend.post_id || index}>
            <span>#{trend.title || trend.name}</span>
            <span>{trend.likes} Shares</span>
          </div>
        )
      })}

    </div>
  )
}

export default TrendCard
